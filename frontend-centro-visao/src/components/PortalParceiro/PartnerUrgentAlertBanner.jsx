import { AlertTriangle, CheckCheck, Eye, Loader2 } from 'lucide-react';

export default function PartnerUrgentAlertBanner({
  pendentes = [],
  onOpenModal,
  onConfirmarTodas,
  confirming = false,
}) {
  if (!pendentes || pendentes.length === 0) return null;

  return (
    <div
      role="alert"
      className="bg-gradient-to-r from-rose-700 via-red-600 to-amber-600 text-white border-b-2 border-amber-300 shadow-lg"
    >
      <div className="max-w-7xl mx-auto px-4 sm:px-6 py-3 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div className="flex items-start sm:items-center gap-3">
          <div className="w-9 h-9 rounded-xl bg-white/20 border border-white/40 flex items-center justify-center shrink-0 animate-pulse">
            <AlertTriangle className="w-5 h-5 text-amber-200" />
          </div>
          <div>
            <p className="text-xs sm:text-sm font-extrabold uppercase tracking-wide">
              ATENÇÃO URGENTE: {pendentes.length} agendamento(s) cancelado(s) pela clínica!
            </p>
            <p className="text-[11px] sm:text-xs text-rose-50 font-medium mt-0.5">
              A profissional alterou ou pausou um período aberto e afetou agendamentos da sua ótica. Verifique os pacientes afetados.
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2 shrink-0">
          <button
            type="button"
            onClick={onOpenModal}
            className="px-3.5 py-2 rounded-xl bg-white text-rose-800 hover:bg-rose-50 font-extrabold text-xs flex items-center gap-1.5 shadow-sm transition-colors"
          >
            <Eye className="w-3.5 h-3.5" />
            <span>Ver Afetados</span>
          </button>
          <button
            type="button"
            onClick={onConfirmarTodas}
            disabled={confirming}
            className="px-3.5 py-2 rounded-xl bg-amber-300 hover:bg-amber-200 text-slate-950 font-extrabold text-xs flex items-center gap-1.5 shadow-sm transition-colors disabled:opacity-60"
          >
            {confirming ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <CheckCheck className="w-3.5 h-3.5" />}
            <span>Confirmar Ciência</span>
          </button>
        </div>
      </div>
    </div>
  );
}
