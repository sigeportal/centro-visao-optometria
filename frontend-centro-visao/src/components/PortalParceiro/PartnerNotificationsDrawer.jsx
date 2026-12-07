import { createPortal } from 'react-dom';
import { AlertTriangle, Bell, Check, CheckCheck, Clock, Loader2, X } from 'lucide-react';

function formatDateTimePt(value) {
  if (!value) return '';
  const d = new Date(value);
  return Number.isNaN(d.getTime()) ? String(value) : d.toLocaleString('pt-BR');
}

export default function PartnerNotificationsDrawer({
  isOpen,
  onClose,
  notificacoes,
  onConfirmarUma,
  onConfirmarTodas,
  confirming = false,
}) {
  if (!isOpen) return null;

  const pendentes = notificacoes?.pendentes || [];
  const historico = notificacoes?.historico || [];

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/50 backdrop-blur-xs flex justify-end">
      <div className="bg-white w-full max-w-md h-full shadow-2xl border-l border-slate-200 flex flex-col text-xs animate-fade-in">
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 py-4 flex items-center justify-between shrink-0">
          <div className="flex items-center gap-2.5">
            <Bell className="w-4 h-4 text-amber-400" />
            <div>
              <h3 className="font-bold text-sm">Notificações da Ótica</h3>
              <p className="text-[11px] text-forest-200/80">
                {pendentes.length > 0 ? `${pendentes.length} alerta(s) pendente(s) de ciência` : 'Nenhum alerta pendente'}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200 hover:text-white transition-colors"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-4 overflow-y-auto flex-1 space-y-4">
          {pendentes.length > 0 && (
            <div className="flex items-center justify-between gap-2 pb-2 border-b border-rose-200">
              <span className="font-extrabold text-rose-700 uppercase text-[10.5px]">Pendentes</span>
              <button
                type="button"
                onClick={onConfirmarTodas}
                disabled={confirming}
                className="text-[11px] font-bold text-rose-700 hover:underline flex items-center gap-1"
              >
                {confirming ? <Loader2 className="w-3 h-3 animate-spin" /> : <CheckCheck className="w-3.5 h-3.5" />}
                <span>Marcar todas como cientes</span>
              </button>
            </div>
          )}

          {historico.length === 0 ? (
            <div className="py-14 text-center text-slate-400">
              <Bell className="w-8 h-8 mx-auto mb-2 opacity-40" />
              <p className="font-semibold">Nenhuma notificação registrada até o momento.</p>
            </div>
          ) : (
            <div className="space-y-2.5">
              {historico.map((item) => (
                <div
                  key={item.id}
                  className={`p-3.5 rounded-xl border space-y-1.5 ${
                    item.lida
                      ? 'bg-slate-50/70 border-slate-200 text-slate-700'
                      : 'bg-rose-50 border-2 border-rose-300 text-rose-950'
                  }`}
                >
                  <div className="flex items-start justify-between gap-2">
                    <span className="font-bold flex items-center gap-1.5">
                      {!item.lida && <AlertTriangle className="w-3.5 h-3.5 text-rose-600 shrink-0" />}
                      <span>{item.titulo}</span>
                    </span>
                    <span className="text-[10px] font-mono text-slate-500 shrink-0">
                      {formatDateTimePt(item.criada_em)}
                    </span>
                  </div>

                  <p className="text-[11.5px] leading-relaxed">{item.mensagem}</p>

                  {item.lida ? (
                    <div className="pt-1 flex items-center gap-1 text-[10.5px] text-emerald-700 font-semibold">
                      <Check className="w-3 h-3" />
                      <span>
                        Ciência confirmada{item.lida_por_nome ? ` por ${item.lida_por_nome}` : ''} em {formatDateTimePt(item.lida_em)}
                      </span>
                    </div>
                  ) : (
                    <div className="pt-1 flex justify-end">
                      <button
                        type="button"
                        onClick={() => onConfirmarUma(item.id)}
                        disabled={confirming}
                        className="px-3 py-1 rounded-lg bg-rose-700 hover:bg-rose-800 text-white font-bold text-[11px] flex items-center gap-1"
                      >
                        <Clock className="w-3 h-3" />
                        <span>Ciente</span>
                      </button>
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}
