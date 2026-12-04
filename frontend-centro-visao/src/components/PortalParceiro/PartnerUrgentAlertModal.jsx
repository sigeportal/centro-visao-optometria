import { createPortal } from 'react-dom';
import { AlertTriangle, CheckCheck, Clock, Loader2, X } from 'lucide-react';

function formatDateTimePt(value) {
  if (!value) return '';
  const d = new Date(value);
  return Number.isNaN(d.getTime()) ? String(value) : d.toLocaleString('pt-BR');
}

export default function PartnerUrgentAlertModal({
  isOpen,
  pendentes = [],
  onMinimize,
  onConfirmarTodas,
  confirming = false,
}) {
  if (!isOpen || !pendentes || pendentes.length === 0) return null;

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-rose-950/75 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border-2 border-rose-500 w-full max-w-2xl max-h-[90vh] shadow-2xl flex flex-col my-auto animate-fade-in text-xs overflow-hidden">
        <div className="shrink-0 bg-gradient-to-r from-rose-700 via-red-600 to-amber-600 text-white px-5 py-4 flex items-center justify-between border-b border-rose-400">
          <div className="flex items-center gap-3">
            <div className="w-10 h-10 rounded-xl bg-white/20 border border-white/40 flex items-center justify-center animate-pulse shrink-0">
              <AlertTriangle className="w-5 h-5 text-amber-200" />
            </div>
            <div>
              <span className="text-[10px] font-black uppercase tracking-widest text-amber-200 block">
                ALERTA CRÍTICO DA CLÍNICA
              </span>
              <h3 className="text-base font-extrabold text-white tracking-tight">
                {pendentes.length} Agendamento(s) Cancelado(s) Automaticamente
              </h3>
            </div>
          </div>
          <button
            type="button"
            onClick={onMinimize}
            disabled={confirming}
            className="p-1.5 rounded-lg hover:bg-white/15 text-white/80 hover:text-white transition-colors"
            title="Minimizar para o banner"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-5 sm:p-6 space-y-3 overflow-y-auto flex-1 bg-rose-50/40">
          <p className="text-xs font-semibold text-rose-950 bg-rose-100/80 border border-rose-200 rounded-xl p-3">
            Os atendimentos abaixo foram cancelados porque a profissional fechou ou adicionou uma pausa na agenda.
            Entre em contato com estes clientes para reagendar em um novo horário.
          </p>

          <div className="space-y-2.5">
            {pendentes.map((item) => (
              <div key={item.id} className="p-3.5 rounded-xl bg-white border-2 border-rose-200 shadow-xs space-y-1">
                <div className="flex items-center justify-between gap-2">
                  <span className="font-extrabold text-rose-800 text-xs">{item.titulo}</span>
                  <span className="text-[10px] font-mono text-slate-500 flex items-center gap-1 shrink-0">
                    <Clock className="w-3 h-3" />
                    {formatDateTimePt(item.criada_em)}
                  </span>
                </div>
                <p className="text-xs font-medium text-slate-800 leading-relaxed">{item.mensagem}</p>
              </div>
            ))}
          </div>
        </div>

        <div className="shrink-0 p-4 bg-white border-t border-rose-200 flex flex-col sm:flex-row sm:items-center justify-between gap-2">
          <span className="text-[11px] text-slate-500 font-medium">
            Ao confirmar ciência, este alerta será removido para todos os usuários da sua ótica e mantido no histórico.
          </span>
          <div className="flex items-center justify-end gap-2 shrink-0">
            <button type="button" onClick={onMinimize} disabled={confirming} className="btn-secondary">
              Ver Depois
            </button>
            <button
              type="button"
              onClick={onConfirmarTodas}
              disabled={confirming}
              className="px-4 py-2 rounded-xl bg-rose-700 hover:bg-rose-800 text-white font-extrabold flex items-center gap-1.5 shadow-sm disabled:opacity-60"
            >
              {confirming ? <Loader2 className="w-4 h-4 animate-spin" /> : <CheckCheck className="w-4 h-4" />}
              <span>Confirmar Ciência (Toda a Ótica)</span>
            </button>
          </div>
        </div>
      </div>
    </div>,
    document.body,
  );
}
