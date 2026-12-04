import { useEffect, useState } from 'react';
import { Loader2 } from 'lucide-react';

export const ESTADOS_BRASIL = [
  'AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA',
  'MT', 'MS', 'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN',
  'RS', 'RO', 'RR', 'SC', 'SP', 'SE', 'TO',
];

const CIDADES_CACHE = new Map();

function readSessionCache(uf) {
  try {
    const raw = sessionStorage.getItem(`ibge_municipios_${uf}`);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

function writeSessionCache(uf, lista) {
  try {
    sessionStorage.setItem(`ibge_municipios_${uf}`, JSON.stringify(lista));
  } catch {
    // ignora quota de sessionStorage
  }
}

export default function CidadeUfSelect({
  estado = '',
  cidade = '',
  onChangeEstado,
  onChangeCidade,
  required = false,
  disabled = false,
  estadoLabel = 'Estado',
  cidadeLabel = 'Cidade',
}) {
  const [cidades, setCidades] = useState([]);
  const [loading, setLoading] = useState(false);
  const [fallbackTexto, setFallbackTexto] = useState(false);

  const ufAtual = String(estado || '').trim().toUpperCase();

  useEffect(() => {
    if (!ufAtual || !ESTADOS_BRASIL.includes(ufAtual)) {
      setCidades([]);
      setFallbackTexto(false);
      setLoading(false);
      return undefined;
    }

    if (CIDADES_CACHE.has(ufAtual)) {
      setCidades(CIDADES_CACHE.get(ufAtual));
      setFallbackTexto(false);
      setLoading(false);
      return undefined;
    }

    const cachedSession = readSessionCache(ufAtual);
    if (cachedSession) {
      CIDADES_CACHE.set(ufAtual, cachedSession);
      setCidades(cachedSession);
      setFallbackTexto(false);
      setLoading(false);
      return undefined;
    }

    const controller = new AbortController();
    setLoading(true);
    setFallbackTexto(false);

    fetch(
      `https://servicodados.ibge.gov.br/api/v1/localidades/estados/${ufAtual}/municipios?orderBy=nome`,
      { signal: controller.signal },
    )
      .then((res) => {
        if (!res.ok) throw new Error('Falha ao consultar IBGE');
        return res.json();
      })
      .then((data) => {
        const nomes = Array.isArray(data)
          ? data.map((item) => item?.nome).filter(Boolean)
          : [];
        if (nomes.length === 0) throw new Error('Lista vazia');
        CIDADES_CACHE.set(ufAtual, nomes);
        writeSessionCache(ufAtual, nomes);
        setCidades(nomes);
      })
      .catch((error) => {
        if (error?.name !== 'AbortError') {
          setCidades([]);
          setFallbackTexto(true);
        }
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false);
      });

    return () => controller.abort();
  }, [ufAtual]);

  const cidadeAtual = String(cidade || '');
  const cidadeForaDaLista = Boolean(
    cidadeAtual
    && cidades.length > 0
    && !cidades.some((nome) => nome.localeCompare(cidadeAtual, 'pt-BR', { sensitivity: 'base' }) === 0),
  );

  const usarInputTexto = !ufAtual || fallbackTexto || (!loading && cidades.length === 0);

  return (
    <div className="grid grid-cols-1 md:grid-cols-2 gap-3.5">
      <div>
        <label className="clinical-label">
          {cidadeLabel} {required && <span className="text-rose-500">*</span>}
        </label>
        <div className="relative">
          {usarInputTexto ? (
            <input
              type="text"
              required={required}
              disabled={disabled}
              placeholder={ufAtual ? 'Digite o nome da cidade' : 'Selecione o Estado ou digite'}
              value={cidadeAtual}
              onChange={(e) => onChangeCidade(e.target.value)}
              className="clinical-input font-medium"
            />
          ) : (
            <select
              required={required}
              disabled={disabled || loading}
              value={cidadeAtual}
              onChange={(e) => onChangeCidade(e.target.value)}
              className="clinical-input font-medium pr-8"
            >
              <option value="">
                {loading ? 'Carregando cidades...' : 'Selecione a cidade'}
              </option>
              {cidadeForaDaLista && (
                <option value={cidadeAtual}>{cidadeAtual}</option>
              )}
              {cidades.map((nome) => (
                <option key={nome} value={nome}>
                  {nome}
                </option>
              ))}
            </select>
          )}
          {loading && (
            <Loader2 className="w-3.5 h-3.5 animate-spin text-forest-700 absolute right-3 top-1/2 -translate-y-1/2 pointer-events-none" />
          )}
        </div>
      </div>

      <div>
        <label className="clinical-label">
          {estadoLabel} {required && <span className="text-rose-500">*</span>}
        </label>
        <select
          required={required}
          disabled={disabled}
          value={ufAtual}
          onChange={(e) => {
            const novaUf = e.target.value;
            onChangeEstado(novaUf);
            if (novaUf !== ufAtual) {
              onChangeCidade('');
            }
          }}
          className="clinical-input font-medium"
        >
          <option value="">Selecione</option>
          {ESTADOS_BRASIL.map((uf) => (
            <option key={uf} value={uf}>
              {uf}
            </option>
          ))}
        </select>
      </div>
    </div>
  );
}
