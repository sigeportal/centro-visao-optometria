import { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertCircle, Ban, Calendar, Edit3, FileText, Glasses, Loader2, Lock, Phone, User, X } from 'lucide-react';
import { obterAgendamentoPortal } from '../../api/portalParceiro';
import { STATUS_LABELS } from '../../domain/agenda';
import { formatDate, formatPhone } from '../../utils/formatters';

export default function PartnerAgendamentoQuickModal({
  agendamentoId,
  refreshKey = 0,
  onClose,
  onEdit,
  onCancel,
  onOpenReceita,
}) {
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [data, setData] = useState(null);

  useEffect(() => {
    if (!agendamentoId) return undefined;
    const controller = new AbortController();
    setLoading(true);
    setError('');
    obterAgendamentoPortal(agendamentoId, { signal: controller.signal })
      .then((res) => setData(res))
      .catch((err) => {
        if (err?.code !== 'ERR_CANCELED') {
          setError(err?.response?.data?.error?.message || err?.message || 'Não foi possível carregar os detalhes.');
        }
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false);
      });
    return () => controller.abort();
  }, [agendamentoId, refreshKey]);

  if (!agendamentoId) return null;

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-lg shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 py-4 flex items-center justify-between">
          <div>
            <span className="text-[10px] font-bold uppercase tracking-wider text-amber-400 block">
              SEU AGENDAMENTO
            </span>
            <h3 className="font-bold text-sm text-white">Detalhes do Horário Ocupado</h3>
          </div>
          <button type="button" onClick={onClose} className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200 hover:text-white">
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-5 space-y-4">
          {loading ? (
            <div className="py-10 flex justify-center items-center gap-2 text-slate-600 font-semibold">
              <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
              <span>Carregando detalhes...</span>
            </div>
          ) : error ? (
            <div className="p-3 bg-rose-50 border border-rose-200 rounded-xl text-rose-800 font-semibold flex items-center gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{error}</span>
            </div>
          ) : data && (
            <>
              <div className="p-3.5 rounded-xl bg-slate-50 border border-slate-200/80 space-y-1">
                <div className="flex items-center justify-between gap-2">
                  <span className="font-bold text-sm text-slate-900 flex items-center gap-1.5">
                    <User className="w-4 h-4 text-forest-700" />
                    {data.paciente?.nome}
                  </span>
                  <span className="badge-confirmed uppercase text-[10px]">
                    {STATUS_LABELS[data.status] || data.status}
                  </span>
                </div>
                <div className="flex flex-wrap gap-3 text-[11px] text-slate-600">
                  {data.paciente?.cpf && <span className="font-mono">CPF: {data.paciente.cpf}</span>}
                  {data.paciente?.celular && (
                    <span className="flex items-center gap-1">
                      <Phone className="w-3 h-3" />
                      {formatPhone(data.paciente.celular)}
                    </span>
                  )}
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 p-3.5 rounded-xl border border-slate-200/80">
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Data e Horário</span>
                  <span className="font-mono font-bold text-slate-900 flex items-center gap-1 mt-0.5">
                    <Calendar className="w-3.5 h-3.5 text-forest-700" />
                    {formatDate(data.data)} • {data.hora_inicio}–{data.hora_fim}
                  </span>
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Profissional</span>
                  <span className="font-bold text-slate-900 block mt-0.5">{data.profissional}</span>
                </div>
                <div className="sm:col-span-2">
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Procedimento</span>
                  <span className="font-bold text-slate-900 flex items-center gap-1 mt-0.5">
                    <FileText className="w-3.5 h-3.5 text-forest-700" />
                    {data.procedimento}
                  </span>
                </div>
                {data.observacao && (
                  <div className="sm:col-span-2">
                    <span className="text-[10px] font-bold uppercase text-slate-400 block">Observações</span>
                    <p className="text-slate-700 mt-0.5">{data.observacao}</p>
                  </div>
                )}
              </div>

              {data.motivo_cancelamento && (
                <div className="p-3 rounded-xl border border-rose-200 bg-rose-50 text-rose-900">
                  <span className="text-[10px] font-bold uppercase text-rose-700 block">Motivo do Cancelamento</span>
                  <p className="font-medium">{data.motivo_cancelamento}</p>
                </div>
              )}

              {!data.pode_editar_agora && !data.pode_cancelar_agora && (
                <div className="text-[11px] text-slate-500 flex items-center gap-1.5 bg-slate-50 border border-slate-200/80 rounded-xl px-3 py-2">
                  <Lock className="w-3.5 h-3.5 text-slate-400 shrink-0" />
                  <span>
                    {['realizada', 'atendida', 'em_atendimento', 'fila_espera'].includes(data.status)
                      ? 'Alteração e cancelamento bloqueados após o início/finalização do atendimento.'
                      : 'Sem permissão habilitada para editar ou cancelar este agendamento.'}
                  </span>
                </div>
              )}
            </>
          )}
        </div>

        <div className="p-4 bg-slate-50 border-t border-slate-200 flex flex-wrap items-center justify-between gap-2">
          <div className="flex flex-wrap items-center gap-2">
            {data?.tem_receita_oculos && onOpenReceita && (
              <button
                type="button"
                onClick={() => onOpenReceita(data)}
                className="px-3 py-1.5 rounded-xl bg-emerald-700 hover:bg-emerald-800 text-white font-bold text-xs flex items-center gap-1.5"
              >
                <Glasses className="w-3.5 h-3.5" />
                <span>Receita de Óculos</span>
              </button>
            )}
            {data?.pode_editar_agora && onEdit && (
              <button
                type="button"
                onClick={() => onEdit(data)}
                className="btn-secondary py-1.5 px-3"
              >
                <Edit3 className="w-3.5 h-3.5" />
                <span>Editar</span>
              </button>
            )}
            {data?.pode_cancelar_agora && onCancel && (
              <button
                type="button"
                onClick={() => onCancel(data)}
                className="px-3 py-1.5 rounded-xl bg-rose-50 hover:bg-rose-100 border border-rose-200 text-rose-700 font-bold text-xs flex items-center gap-1.5"
              >
                <Ban className="w-3.5 h-3.5" />
                <span>Cancelar</span>
              </button>
            )}
          </div>
          <button type="button" onClick={onClose} className="btn-secondary">
            Fechar
          </button>
        </div>
      </div>
    </div>,
    document.body,
  );
}
