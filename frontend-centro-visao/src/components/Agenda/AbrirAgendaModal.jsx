import { useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertCircle, Loader2, MapPin, Plus, Save, Trash2, X } from 'lucide-react';
import CidadeUfSelect from '../Common/CidadeUfSelect';
import { addDays, toIsoDate } from '../../domain/agenda';

function errorMessageOf(error) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || 'Não foi possível abrir a agenda.';
}

function normalizarTexto(texto) {
  return String(texto || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .replace(/\s+/g, ' ')
    .toUpperCase();
}

export default function AbrirAgendaModal({
  isOpen,
  onClose,
  onSave,
  professionals = [],
  partnerships = [],
  defaultDoctorId = '',
}) {
  const defaultDate = toIsoDate(addDays(new Date(), 1));
  const [profissionalId, setProfissionalId] = useState(
    () => (defaultDoctorId && defaultDoctorId !== 'all' ? defaultDoctorId : professionals[0]?.id || ''),
  );
  const [data, setData] = useState(defaultDate);
  const [horaInicio, setHoraInicio] = useState('08:00');
  const [horaFim, setHoraFim] = useState('17:00');
  const [cidade, setCidade] = useState('');
  const [estado, setEstado] = useState('MS');
  const [escopo, setEscopo] = useState('cidade'); // 'cidade' | 'otica'
  const [parceriaId, setParceriaId] = useState('');
  const [observacao, setObservacao] = useState('');
  const [pausas, setPausas] = useState([
    { hora_inicio: '12:00', hora_fim: '13:00', motivo: 'Almoço' },
  ]);
  const [saving, setSaving] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');

  const parceriasDaCidade = useMemo(() => {
    const cityNorm = normalizarTexto(cidade);
    const ufNorm = String(estado || '').trim().toUpperCase();
    if (!cityNorm || !ufNorm) return [];
    return partnerships.filter(
      (p) => normalizarTexto(p.cidade) === cityNorm && String(p.estado || '').trim().toUpperCase() === ufNorm,
    );
  }, [partnerships, cidade, estado]);

  const isTimeValid = Boolean(horaInicio && horaFim && horaInicio < horaFim);

  const pausasValidation = useMemo(() => pausas.map((pausa, idx) => {
    const ini = String(pausa?.hora_inicio || '').trim();
    const fim = String(pausa?.hora_fim || '').trim();
    if (!ini || !fim) {
      return 'Informe o horário de início e término da pausa.';
    }
    if (ini >= fim) {
      return 'O horário de término da pausa deve ser posterior ao início.';
    }
    if (isTimeValid && (ini < horaInicio || fim > horaFim)) {
      return `Pausa fora do período de atendimento (${horaInicio} às ${horaFim}). Remova ou ajuste este intervalo.`;
    }
    const overlap = pausas.some((other, otherIdx) => {
      if (otherIdx === idx) return false;
      const oIni = String(other?.hora_inicio || '').trim();
      const oFim = String(other?.hora_fim || '').trim();
      if (!oIni || !oFim || oIni >= oFim) return false;
      return ini < oFim && fim > oIni;
    });
    if (overlap) {
      return 'Esta pausa se sobrepõe a outra pausa cadastrada.';
    }
    return '';
  }), [pausas, horaInicio, horaFim, isTimeValid]);

  if (!isOpen) return null;

  const firstPauseError = pausasValidation.find(Boolean) || '';

  const handleAddPausa = () => {
    setErrorMessage('');
    setPausas((prev) => [...prev, { hora_inicio: '15:00', hora_fim: '15:30', motivo: '' }]);
  };

  const handleUpdatePausa = (index, field, value) => {
    setErrorMessage('');
    setPausas((prev) => prev.map((item, idx) => (idx === index ? { ...item, [field]: value } : item)));
  };

  const handleRemovePausa = (index) => {
    setErrorMessage('');
    setPausas((prev) => prev.filter((_, idx) => idx !== index));
  };

  const handleSubmit = async (event) => {
    event.preventDefault();
    if (saving) return;

    if (!isTimeValid) {
      setErrorMessage('O horário de término do atendimento deve ser posterior ao início.');
      return;
    }

    if (escopo === 'otica' && !parceriaId) {
      setErrorMessage('Selecione a ótica específica ou altere o escopo para todas as óticas da cidade.');
      return;
    }

    if (firstPauseError) {
      setErrorMessage(firstPauseError);
      return;
    }

    setSaving(true);
    setErrorMessage('');
    try {
      await onSave({
        profissional_id: Number(profissionalId),
        data,
        hora_inicio: horaInicio,
        hora_fim: horaFim,
        cidade: cidade.trim(),
        estado: estado.trim().toUpperCase(),
        parceria_id: escopo === 'otica' ? Number(parceriaId) : 0,
        observacao: observacao.trim(),
        pausas: pausas
          .filter((p) => p.hora_inicio && p.hora_fim)
          .map((p) => ({
            hora_inicio: p.hora_inicio,
            hora_fim: p.hora_fim,
            motivo: String(p.motivo || '').trim(),
          })),
      });
      onClose();
    } catch (error) {
      setErrorMessage(errorMessageOf(error));
    } finally {
      setSaving(false);
    }
  };

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-2xl max-h-[92vh] shadow-modal flex flex-col my-auto animate-fade-in text-xs overflow-hidden">
        {/* Header */}
        <div className="shrink-0 bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white p-4 sm:p-5 flex items-center justify-between border-b border-forest-700/60">
          <div className="flex items-center space-x-3">
            <div className="w-9 h-9 rounded-xl bg-forest-800 border border-forest-600 flex items-center justify-center text-amber-400 font-bold shadow-hairline">
              <MapPin className="w-4 h-4" />
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-amber-400 block">
                PORTAL DO PARCEIRO
              </span>
              <h3 className="font-bold text-sm tracking-tight text-white">Abrir Agenda para Cidade / Ótica</h3>
              <p className="text-[11px] text-forest-200/80">
                Libera o período escolhido apenas para óticas da cidade selecionada (ou uma ótica específica).
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            disabled={saving}
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200/70 hover:text-white transition-colors"
            title="Fechar"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Form Body + Fixed Footer */}
        <form onSubmit={handleSubmit} className="flex flex-col flex-1 min-h-0">
          <div className="p-5 sm:p-6 space-y-4 overflow-y-auto flex-1">
            {/* Profissional + Data + Horarios */}
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
              <div>
                <label className="clinical-label">Profissional <span className="text-rose-500">*</span></label>
                <select
                  required
                  value={profissionalId}
                  onChange={(e) => { setProfissionalId(e.target.value); setErrorMessage(''); }}
                  disabled={saving}
                  className="clinical-input font-semibold"
                >
                  <option value="">Selecione</option>
                  {professionals.map((p) => (
                    <option key={p.id} value={p.id}>{p.name}</option>
                  ))}
                </select>
              </div>

              <div>
                <label className="clinical-label">Data do Atendimento <span className="text-rose-500">*</span></label>
                <input
                  type="date"
                  required
                  value={data}
                  onChange={(e) => { setData(e.target.value); setErrorMessage(''); }}
                  disabled={saving}
                  className="clinical-input font-mono font-bold"
                />
              </div>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
              <div>
                <label className="clinical-label">Horário de Início <span className="text-rose-500">*</span></label>
                <input
                  type="time"
                  required
                  value={horaInicio}
                  onChange={(e) => { setHoraInicio(e.target.value); setErrorMessage(''); }}
                  disabled={saving}
                  className="clinical-input font-mono font-bold"
                />
              </div>
              <div>
                <label className="clinical-label">Horário de Término <span className="text-rose-500">*</span></label>
                <input
                  type="time"
                  required
                  value={horaFim}
                  onChange={(e) => { setHoraFim(e.target.value); setErrorMessage(''); }}
                  disabled={saving}
                  className={`clinical-input font-mono font-bold ${!isTimeValid ? 'border-rose-400 bg-rose-50' : ''}`}
                />
              </div>
            </div>

          {!isTimeValid && (
            <div className="p-2.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 flex items-center gap-2 font-semibold">
              <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" />
              <span>O horário de término deve ser posterior ao início.</span>
            </div>
          )}

          {/* Cidade / UF */}
          <CidadeUfSelect
            required
            cidade={cidade}
            estado={estado}
            onChangeCidade={(novaCidade) => {
              setCidade(novaCidade);
              setParceriaId('');
            }}
            onChangeEstado={(novoEstado) => {
              setEstado(novoEstado);
              setParceriaId('');
            }}
            disabled={saving}
            cidadeLabel="Cidade do Atendimento"
            estadoLabel="Estado (UF)"
          />

          {/* Escopo */}
          <div className="p-4 rounded-xl border border-slate-200/80 bg-slate-50/70 space-y-3">
            <label className="clinical-label mb-0">Quem poderá agendar neste período?</label>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
              <label className={`flex items-start gap-2.5 p-3 rounded-xl border cursor-pointer transition-colors ${
                escopo === 'cidade' ? 'bg-white border-forest-600 shadow-hairline' : 'bg-white/60 border-slate-200'
              }`}>
                <input
                  type="radio"
                  name="escopo_agenda"
                  checked={escopo === 'cidade'}
                  onChange={() => { setEscopo('cidade'); setParceriaId(''); }}
                  className="mt-0.5 text-forest-700 focus:ring-forest-700"
                />
                <div>
                  <span className="block font-bold text-slate-900">Todas as óticas da cidade</span>
                  <span className="block text-[10.5px] text-slate-500 mt-0.5">
                    Qualquer ótica ativa cadastrada nesta cidade/UF poderá ver e agendar.
                  </span>
                </div>
              </label>

              <label className={`flex items-start gap-2.5 p-3 rounded-xl border cursor-pointer transition-colors ${
                escopo === 'otica' ? 'bg-white border-forest-600 shadow-hairline' : 'bg-white/60 border-slate-200'
              }`}>
                <input
                  type="radio"
                  name="escopo_agenda"
                  checked={escopo === 'otica'}
                  onChange={() => setEscopo('otica')}
                  className="mt-0.5 text-forest-700 focus:ring-forest-700"
                />
                <div>
                  <span className="block font-bold text-slate-900">Somente uma ótica específica</span>
                  <span className="block text-[10.5px] text-slate-500 mt-0.5">
                    Restringe o bloco exclusivamente para uma ótica escolhida abaixo.
                  </span>
                </div>
              </label>
            </div>

            {escopo === 'otica' && (
              <div>
                <label className="clinical-label">Ótica exclusiva <span className="text-rose-500">*</span></label>
                {parceriasDaCidade.length === 0 ? (
                  <p className="text-[11px] text-amber-800 bg-amber-50 border border-amber-200 rounded-xl p-2.5 font-medium">
                    {cidade
                      ? `Nenhuma ótica ativa cadastrada em ${cidade}/${estado}.`
                      : 'Selecione a Cidade e o Estado acima para listar as óticas locais.'}
                  </p>
                ) : (
                  <select
                    required
                    value={parceriaId}
                    onChange={(e) => setParceriaId(e.target.value)}
                    disabled={saving}
                    className="clinical-input font-semibold"
                  >
                    <option value="">Selecione a ótica</option>
                    {parceriasDaCidade.map((p) => (
                      <option key={p.id} value={p.id}>{p.nome}</option>
                    ))}
                  </select>
                )}
              </div>
            )}
          </div>

          {/* Pausas */}
          <div className="p-4 rounded-xl border border-slate-200/80 space-y-3">
            <div className="flex items-center justify-between">
              <div>
                <h4 className="font-bold text-slate-900">Intervalos / Pausas</h4>
                <p className="text-[10.5px] text-slate-400">Adicione pausas para almoço, deslocamento ou descanso.</p>
              </div>
              <button type="button" onClick={handleAddPausa} disabled={saving} className="btn-secondary py-1 px-2.5 text-[11px]">
                <Plus className="w-3.5 h-3.5" />
                <span>Adicionar Pausa</span>
              </button>
            </div>

            {pausas.length === 0 ? (
              <p className="text-[11px] text-slate-400 italic">Nenhuma pausa configurada neste período.</p>
            ) : (
              <div className="space-y-2">
                {pausas.map((pausa, idx) => {
                  const pausaErro = pausasValidation[idx];
                  return (
                    <div
                      key={idx}
                      className={`p-2.5 rounded-xl border space-y-1.5 ${
                        pausaErro
                          ? 'bg-rose-50/70 border-rose-300'
                          : 'bg-slate-50 border-slate-200/70'
                      }`}
                    >
                      <div className="grid grid-cols-1 sm:grid-cols-12 gap-2 items-center">
                        <div className="sm:col-span-3">
                          <input
                            type="time"
                            required
                            value={pausa.hora_inicio}
                            onChange={(e) => handleUpdatePausa(idx, 'hora_inicio', e.target.value)}
                            className={`clinical-input font-mono text-xs ${pausaErro ? 'border-rose-300' : ''}`}
                            aria-label="Início da pausa"
                          />
                        </div>
                        <div className="sm:col-span-3">
                          <input
                            type="time"
                            required
                            value={pausa.hora_fim}
                            onChange={(e) => handleUpdatePausa(idx, 'hora_fim', e.target.value)}
                            className={`clinical-input font-mono text-xs ${pausaErro ? 'border-rose-300' : ''}`}
                            aria-label="Término da pausa"
                          />
                        </div>
                        <div className="sm:col-span-5">
                          <input
                            type="text"
                            maxLength={200}
                            placeholder="Motivo (ex.: Almoço)"
                            value={pausa.motivo}
                            onChange={(e) => handleUpdatePausa(idx, 'motivo', e.target.value)}
                            className="clinical-input text-xs"
                          />
                        </div>
                        <div className="sm:col-span-1 flex justify-end">
                          <button
                            type="button"
                            onClick={() => handleRemovePausa(idx)}
                            className="p-2 rounded-lg text-slate-400 hover:text-rose-600 hover:bg-rose-50 transition-colors"
                            title="Remover pausa"
                          >
                            <Trash2 className="w-4 h-4" />
                          </button>
                        </div>
                      </div>
                      {pausaErro && (
                        <p className="text-[11px] font-semibold text-rose-700 flex items-center gap-1.5">
                          <AlertCircle className="w-3.5 h-3.5 shrink-0" />
                          <span>{pausaErro}</span>
                        </p>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
          </div>

          {/* Observacao */}
          <div>
            <label className="clinical-label">Observações</label>
            <textarea
              rows={2}
              maxLength={500}
              placeholder="Ex.: Atendimento itinerante na cidade..."
              value={observacao}
              onChange={(e) => setObservacao(e.target.value)}
              disabled={saving}
              className="w-full px-3.5 py-2 bg-white border border-slate-200 rounded-xl font-medium text-slate-900 outline-none focus:border-forest-700 focus:ring-2 focus:ring-forest-700/10 text-xs"
            />
          </div>
          </div>

          {/* Erro fixo + Footer */}
          <div className="shrink-0 p-4 sm:px-6 bg-slate-50/90 border-t border-slate-200 space-y-3">
            {errorMessage && (
              <div className="p-3 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 flex items-start space-x-2 text-xs font-semibold" role="alert">
                <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
                <span>{errorMessage}</span>
              </div>
            )}
            <div className="flex justify-end gap-2">
              <button type="button" onClick={onClose} disabled={saving} className="btn-secondary">
                Cancelar
              </button>
              <button type="submit" disabled={saving || !isTimeValid} className="btn-primary">
                {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Save className="w-4 h-4" />}
                <span>{saving ? 'Abrindo...' : 'Abrir Agenda'}</span>
              </button>
            </div>
          </div>
        </form>
      </div>
    </div>,
    document.body,
  );
}
