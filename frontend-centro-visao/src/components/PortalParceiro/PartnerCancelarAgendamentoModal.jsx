import { useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertTriangle, Loader2, X } from 'lucide-react';
import { cancelarAgendamentoPortal } from '../../api/portalParceiro';
import { formatDate } from '../../utils/formatters';

export default function PartnerCancelarAgendamentoModal({ agendamento, onClose, onCanceled }) {
  const [motivo, setMotivo] = useState('');
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');

  if (!agendamento) return null;

  const handleConfirm = async (e) => {
    e.preventDefault();
    if (saving) return;
    setSaving(true);
    setError('');
    try {
      const updated = await cancelarAgendamentoPortal(agendamento.id, motivo.trim());
      onCanceled?.(updated);
      onClose?.();
    } catch (err) {
      setError(
        err?.response?.data?.error?.message
        || err?.response?.data?.message
        || err?.message
        || 'Não foi possível cancelar o agendamento.',
      );
    } finally {
      setSaving(false);
    }
  };

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-rose-200 w-full max-w-md shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
        <div className="bg-rose-700 text-white px-5 py-3.5 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <AlertTriangle className="w-5 h-5 text-amber-200" />
            <h3 className="font-bold text-sm">Confirmar Cancelamento</h3>
          </div>
          <button type="button" onClick={onClose} className="p-1 rounded-lg hover:bg-white/10">
            <X className="w-4 h-4" />
          </button>
        </div>

        <form onSubmit={handleConfirm} className="p-5 space-y-4">
          {error && (
            <div className="p-3 bg-rose-50 border border-rose-200 rounded-xl text-rose-800 font-semibold">
              {error}
            </div>
          )}

          <p className="text-slate-700 leading-relaxed">
            Deseja cancelar o agendamento de <strong className="text-slate-900">{agendamento.paciente?.nome}</strong> em{' '}
            <strong className="font-mono">{formatDate(agendamento.data)} às {agendamento.hora_inicio}</strong>?
            O horário voltará a ficar livre na agenda aberta.
          </p>

          <div>
            <label className="clinical-label">Motivo do cancelamento (opcional)</label>
            <textarea
              rows={2}
              maxLength={350}
              value={motivo}
              onChange={(e) => setMotivo(e.target.value)}
              placeholder="Ex.: Paciente solicitou remarcação..."
              className="w-full px-3.5 py-2 bg-white border border-slate-200 rounded-xl font-medium text-slate-900 outline-none focus:border-rose-600 text-xs"
            />
          </div>

          <div className="pt-2 border-t border-slate-100 flex justify-end gap-2">
            <button type="button" onClick={onClose} disabled={saving} className="btn-secondary">
              Voltar
            </button>
            <button
              type="submit"
              disabled={saving}
              className="px-4 py-2 rounded-xl bg-rose-700 hover:bg-rose-800 text-white font-bold text-xs flex items-center gap-1.5 disabled:opacity-60"
            >
              {saving && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
              <span>{saving ? 'Cancelando...' : 'Confirmar Cancelamento'}</span>
            </button>
          </div>
        </form>
      </div>
    </div>,
    document.body,
  );
}
