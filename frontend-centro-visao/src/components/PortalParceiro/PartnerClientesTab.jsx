import { useCallback, useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle,
  Calendar,
  Glasses,
  History,
  Loader2,
  Lock,
  Phone,
  Search,
  User,
  Users,
  X,
} from 'lucide-react';
import {
  listarAgendamentosClientePortal,
  listarClientesPortal,
  resolvePortalAssetUrl,
} from '../../api/portalParceiro';
import { STATUS_LABELS } from '../../domain/agenda';
import { formatDate, formatPhone } from '../../utils/formatters';
import PartnerReceitaOculosModal from './PartnerReceitaOculosModal';

export default function PartnerClientesTab() {
  const [busca, setBusca] = useState('');
  const [buscaDebounced, setBuscaDebounced] = useState('');
  const [clientes, setClientes] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const [selectedCliente, setSelectedCliente] = useState(null);
  const [historico, setHistorico] = useState([]);
  const [loadingHistorico, setLoadingHistorico] = useState(false);
  const [receitaAgdId, setReceitaAgdId] = useState(null);

  useEffect(() => {
    const t = setTimeout(() => setBuscaDebounced(busca.trim()), 300);
    return () => clearTimeout(t);
  }, [busca]);

  const loadClientes = useCallback(async (signal) => {
    setLoading(true);
    setError('');
    try {
      const data = await listarClientesPortal(
        { busca: buscaDebounced || undefined },
        { signal },
      );
      setClientes(data);
    } catch (err) {
      if (err?.code !== 'ERR_CANCELED') {
        setClientes([]);
        setError(err?.response?.data?.error?.message || err?.message || 'Não foi possível carregar seus clientes.');
      }
    } finally {
      if (!signal?.aborted) setLoading(false);
    }
  }, [buscaDebounced]);

  useEffect(() => {
    const controller = new AbortController();
    loadClientes(controller.signal);
    return () => controller.abort();
  }, [loadClientes]);

  const handleOpenHistorico = async (cliente) => {
    setSelectedCliente(cliente);
    setHistorico([]);
    setLoadingHistorico(true);
    try {
      const rows = await listarAgendamentosClientePortal(cliente.id);
      setHistorico(rows);
    } catch {
      setHistorico([]);
    } finally {
      setLoadingHistorico(false);
    }
  };

  return (
    <div className="space-y-4">
      <div className="clinical-panel p-4 space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="font-bold text-sm text-slate-900 flex items-center gap-1.5">
              <Users className="w-4 h-4 text-forest-700" />
              <span>Meus Clientes Vinculados</span>
            </h2>
            <p className="text-[11px] text-slate-500">
              Aqui aparecem somente clientes com agendamentos ou consultas vinculadas à sua ótica.
            </p>
          </div>
          <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-slate-100 border border-slate-200 text-slate-600 text-[10.5px] font-semibold">
            <Lock className="w-3 h-3" />
            Dados cadastrais em somente leitura
          </span>
        </div>

        <div className="relative max-w-lg">
          <Search className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" />
          <input
            type="text"
            value={busca}
            onChange={(e) => setBusca(e.target.value)}
            placeholder="Filtrar nos seus clientes por nome, CPF ou celular..."
            className="clinical-input pl-8"
          />
        </div>
      </div>

      {error && (
        <div className="p-3.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 font-semibold flex items-center gap-2">
          <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" />
          <span>{error}</span>
        </div>
      )}

      {loading ? (
        <div className="clinical-panel py-16 flex justify-center items-center gap-2 text-slate-600 font-semibold">
          <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
          <span>Carregando clientes da parceria...</span>
        </div>
      ) : clientes.length === 0 ? (
        <div className="clinical-panel py-16 text-center text-slate-400 space-y-1.5">
          <Users className="w-8 h-8 mx-auto opacity-40" />
          <p className="font-semibold text-slate-600">Nenhum cliente vinculado encontrado.</p>
          <p className="text-[11px] text-slate-400">
            Para vincular um novo cliente à ótica, realize um agendamento pela aba Agendar.
          </p>
        </div>
      ) : (
        <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3">
          {clientes.map((cliente) => (
            <div key={cliente.id} className="clinical-panel p-4 flex flex-col justify-between gap-3">
              <div className="flex items-start gap-3">
                {cliente.foto_url ? (
                  <img
                    src={resolvePortalAssetUrl(cliente.foto_url)}
                    alt={cliente.nome}
                    className="w-12 h-12 rounded-xl object-cover border border-slate-200 shrink-0"
                  />
                ) : (
                  <div className="w-12 h-12 rounded-xl bg-forest-50 border border-forest-200 text-forest-800 flex items-center justify-center shrink-0">
                    <User className="w-5 h-5" />
                  </div>
                )}
                <div className="min-w-0 flex-1">
                  <h3 className="font-bold text-sm text-slate-900 truncate">{cliente.nome}</h3>
                  <p className="font-mono text-[11px] text-slate-600">{cliente.cpf || 'CPF não informado'}</p>
                  {cliente.celular && (
                    <p className="text-[11px] text-slate-500 flex items-center gap-1 mt-0.5">
                      <Phone className="w-3 h-3" />
                      {formatPhone(cliente.celular)}
                    </p>
                  )}
                </div>
              </div>

              <div className="grid grid-cols-2 gap-2 p-2.5 rounded-xl bg-slate-50 border border-slate-200/70 text-[11px]">
                <div>
                  <span className="text-[9.5px] font-bold uppercase text-slate-400 block">Nascimento</span>
                  <span className="font-mono font-semibold text-slate-800">
                    {cliente.data_nascimento ? formatDate(cliente.data_nascimento) : '—'}
                  </span>
                </div>
                <div>
                  <span className="text-[9.5px] font-bold uppercase text-slate-400 block">Agendamentos aqui</span>
                  <span className="font-mono font-bold text-forest-900">
                    {cliente.total_agendamentos || 0}
                  </span>
                </div>
                {cliente.ultimo_agendamento_em && (
                  <div className="col-span-2">
                    <span className="text-[9.5px] font-bold uppercase text-slate-400 block">Último registro nesta ótica</span>
                    <span className="font-mono text-slate-700">{formatDate(cliente.ultimo_agendamento_em)}</span>
                  </div>
                )}
              </div>

              <div className="flex items-center justify-between gap-2 pt-1">
                {cliente.tem_receita_oculos ? (
                  <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-emerald-50 border border-emerald-200 text-emerald-800 text-[10px] font-bold">
                    <Glasses className="w-3 h-3" />
                    Receita disponível
                  </span>
                ) : (
                  <span className="text-[10.5px] text-slate-400">Sem receita emitida</span>
                )}

                <button
                  type="button"
                  onClick={() => handleOpenHistorico(cliente)}
                  className="btn-secondary py-1.5 px-3 text-[11px]"
                >
                  <History className="w-3.5 h-3.5" />
                  <span>Ver Histórico na Ótica</span>
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {/* Modal Histórico do Cliente na Parceria */}
      {selectedCliente && createPortal(
        <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
          <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-2xl shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
            <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 py-4 flex items-center justify-between">
              <div>
                <span className="text-[10px] font-bold uppercase tracking-wider text-amber-300 block">
                  Histórico Exclusivo da Ótica
                </span>
                <h3 className="font-bold text-sm text-white">{selectedCliente.nome}</h3>
                <p className="text-[11px] font-mono text-forest-200">{selectedCliente.cpf}</p>
              </div>
              <button
                type="button"
                onClick={() => setSelectedCliente(null)}
                className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200 hover:text-white"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="p-5 space-y-3 max-h-[70vh] overflow-y-auto">
              <p className="text-[11px] text-slate-500">
                Exibindo apenas os agendamentos e receitas de óculos vinculados à sua ótica.
                Para alterar dados cadastrais do paciente, entre em contato com a recepção do Centro Visão.
              </p>

              {loadingHistorico ? (
                <div className="py-10 flex justify-center items-center gap-2 text-slate-600 font-semibold">
                  <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
                  <span>Carregando histórico...</span>
                </div>
              ) : historico.length === 0 ? (
                <div className="py-8 text-center text-slate-400">
                  <Calendar className="w-7 h-7 mx-auto opacity-40 mb-1" />
                  <p>Nenhum registro encontrado para este paciente nesta ótica.</p>
                </div>
              ) : (
                <div className="space-y-2.5">
                  {historico.map((agd) => (
                    <div key={agd.id} className="p-3.5 rounded-xl border border-slate-200 bg-slate-50/70 flex flex-wrap items-center justify-between gap-3">
                      <div className="space-y-0.5">
                        <div className="flex items-center gap-2">
                          <span className="font-mono font-bold text-slate-900">
                            {formatDate(agd.data)} • {agd.hora_inicio}–{agd.hora_fim}
                          </span>
                          <span className="px-2 py-0.5 rounded-full bg-white border border-slate-200 text-[10px] font-bold uppercase text-slate-700">
                            {STATUS_LABELS[agd.status] || (agd.status === 'atendida' ? 'Concluído' : agd.status)}
                          </span>
                        </div>
                        <p className="text-[11px] text-slate-600">
                          <strong className="text-slate-800">{agd.profissional}</strong> • {agd.procedimento}
                        </p>
                        {agd.motivo_cancelamento && (
                          <p className="text-[10.5px] text-rose-700">{agd.motivo_cancelamento}</p>
                        )}
                      </div>

                      {agd.tem_receita_oculos && (
                        <button
                          type="button"
                          onClick={() => setReceitaAgdId(agd.id)}
                          className="px-3 py-1.5 rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-bold text-[11px] inline-flex items-center gap-1.5"
                        >
                          <Glasses className="w-3.5 h-3.5" />
                          <span>Receita de Óculos</span>
                        </button>
                      )}
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div className="p-4 bg-slate-50 border-t border-slate-200 flex justify-end">
              <button type="button" onClick={() => setSelectedCliente(null)} className="btn-secondary">
                Fechar
              </button>
            </div>
          </div>
        </div>,
        document.body,
      )}

      <PartnerReceitaOculosModal
        agendamentoId={receitaAgdId}
        onClose={() => setReceitaAgdId(null)}
      />
    </div>
  );
}
