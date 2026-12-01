import { createPortal } from 'react-dom';
import { Loader2, UserCheck, UserX, X } from 'lucide-react';

export default function ConfirmarStatusPacienteModal({
  isOpen,
  patient,
  nextActive,
  loading = false,
  onClose,
  onConfirm,
}) {
  if (!isOpen || !patient) return null;

  const isInactivating = !nextActive;

  return createPortal(
    <div className="fixed inset-0 z-[2147483647] w-screen h-[100dvh] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-4 overflow-y-auto isolate">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-md shadow-modal my-auto overflow-hidden animate-fade-in">
        <div className={`px-5 py-4 flex items-center justify-between border-b ${
          isInactivating
            ? 'bg-amber-50/70 border-amber-200/80'
            : 'bg-emerald-50/70 border-emerald-200/80'
        }`}>
          <div className="flex items-center gap-2.5">
            <div className={`w-8 h-8 rounded-lg flex items-center justify-center border ${
              isInactivating
                ? 'bg-amber-100 text-amber-800 border-amber-200'
                : 'bg-emerald-100 text-emerald-800 border-emerald-200'
            }`}>
              {isInactivating ? <UserX className="w-4 h-4" /> : <UserCheck className="w-4 h-4" />}
            </div>
            <div>
              <h3 className="text-sm font-bold text-slate-900">
                {isInactivating ? 'Inativar Paciente' : 'Reativar Paciente'}
              </h3>
              <p className="text-[11px] text-slate-500">
                Confirmação de alteração cadastral
              </p>
            </div>
          </div>
          <button
            type="button"
            disabled={loading}
            onClick={onClose}
            className="p-1.5 rounded-lg hover:bg-white/80 text-slate-500 hover:text-slate-700 transition-colors"
            title="Fechar"
          >
            <X className="w-4 h-4" />
          </button>
        </div>

        <div className="p-5 space-y-3 text-xs text-slate-600 leading-relaxed">
          <p>
            {isInactivating ? 'Deseja realmente inativar o paciente ' : 'Deseja reativar o paciente '}
            <span className="font-bold text-slate-900">{patient.name}</span>?
          </p>
          {isInactivating ? (
            <p className="bg-slate-50 border border-slate-200/80 rounded-xl p-3 text-[11px] text-slate-600">
              Ele será removido da lista de <strong className="text-slate-800">Pacientes Ativos</strong> e movido para <strong className="text-slate-800">Pacientes Inativos</strong>. Todo o histórico clínico e documentos serão preservados, e novos agendamentos ficarão bloqueados até uma reativação.
            </p>
          ) : (
            <p className="bg-emerald-50/60 border border-emerald-200/80 rounded-xl p-3 text-[11px] text-emerald-900">
              O cadastro retornará imediatamente para <strong className="text-emerald-950">Pacientes Ativos</strong> e voltará a ficar disponível para agendamentos e atendimentos.
            </p>
          )}
        </div>

        <div className="px-5 py-3.5 bg-slate-50/80 border-t border-slate-200/80 flex items-center justify-end gap-2 text-xs">
          <button
            type="button"
            disabled={loading}
            onClick={onClose}
            className="btn-secondary"
          >
            Cancelar
          </button>
          <button
            type="button"
            disabled={loading}
            onClick={onConfirm}
            className={isInactivating
              ? 'px-4 py-2 rounded-xl font-bold text-white bg-amber-600 hover:bg-amber-700 disabled:opacity-60 inline-flex items-center gap-1.5 transition-colors shadow-hairline'
              : 'btn-primary'
            }
          >
            {loading ? (
              <Loader2 className="w-4 h-4 animate-spin" />
            ) : isInactivating ? (
              <UserX className="w-4 h-4" />
            ) : (
              <UserCheck className="w-4 h-4" />
            )}
            <span>
              {loading
                ? 'Processando...'
                : isInactivating
                  ? 'Confirmar Inativação'
                  : 'Confirmar Reativação'}
            </span>
          </button>
        </div>
      </div>
    </div>,
    document.body,
  );
}
