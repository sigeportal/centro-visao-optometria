import { useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle,
  AlertTriangle,
  Ban,
  Building2,
  Calendar,
  Clock,
  Loader2,
  MapPin,
  Plus,
  Trash2,
  User,
  X,
} from 'lucide-react';
import {
  cancelarDisponibilidadeAgenda,
  criarPausaBloco,
  obterImpactoCancelamentoBloco,
  obterImpactoPausaBloco,
  removerPausaBloco,
} from '../../api/agenda';
import { formatDate } from '../../utils/formatters';

function errorMessageOf(error, fallback) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || fallback;
}

export default function GerenciarBlocoAgendaModal({
  bloco,
  onClose,
  onUpdated,
  canEdit = true,
}) {
  const [pausaForm, setPausaForm] = useState({ hora_inicio: '12:00', hora_fim: '13:00', motivo: 'Almoço' });
  const [showNewPausa, setShowNewPausa] = useState(false);
  const [pausaImpacto, setPausaImpacto] = useState(null);
  const [cancelImpacto, setCancelImpacto] = useState(null);
  const [motivoCancelamento, setMotivoCancelamento] = useState('');
  const [loadingAction, setLoadingAction] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');

  useEffect(() => {
    setShowNewPausa(false);
    setPausaImpacto(null);
    setCancelImpacto(null);
    setMotivoCancelamento('');
    setErrorMessage('');
  }, [bloco?.id]);

  if (!bloco) return null;

  const handlePrepararPausa = async (event) => {
    event.preventDefault();
    if (loadingAction) return;

    const ini = String(pausaForm.hora_inicio || '').trim();
    const fim = String(pausaForm.hora_fim || '').trim();
    if (!ini || !fim || ini >= fim) {
      setErrorMessage('O horário de término da pausa deve ser posterior ao início.');
      return;
    }
    if (ini < bloco.startTime || fim > bloco.endTime) {
      setErrorMessage(`A pausa deve estar dentro do período aberto (${bloco.startTime} às ${bloco.endTime}).`);
      return;
    }

    setLoadingAction(true);
    setErrorMessage('');
    try {
      const impacto = await obterImpactoPausaBloco(bloco.id, {
        hora_inicio: pausaForm.hora_inicio,
        hora_fim: pausaForm.hora_fim,
      });

      if (impacto.total_afetados === 0) {
        await criarPausaBloco(bloco.id, {
          ...pausaForm,
          confirmar_cancelamento: false,
        });
        setShowNewPausa(false);
        setPausaImpacto(null);
        await onUpdated?.('Pausa adicionada com sucesso.');
      } else {
        setPausaImpacto(impacto);
      }
    } catch (error) {
      setErrorMessage(errorMessageOf(error, 'Não foi possível verificar o intervalo da pausa.'));
    } finally {
      setLoadingAction(false);
    }
  };

  const handleConfirmarPausaComCancelamento = async () => {
    if (loadingAction) return;
    setLoadingAction(true);
    setErrorMessage('');
    try {
      const result = await criarPausaBloco(bloco.id, {
        ...pausaForm,
        confirmar_cancelamento: true,
      });
      setShowNewPausa(false);
      setPausaImpacto(null);
      await onUpdated?.(
        `Pausa criada. ${result.agendamentos_cancelados || 0} agendamento(s) cancelado(s) e ótica(s) notificada(s).`,
      );
    } catch (error) {
      setErrorMessage(errorMessageOf(error, 'Não foi possível criar a pausa.'));
    } finally {
      setLoadingAction(false);
    }
  };

  const handleRemoverPausa = async (pausaId) => {
    if (loadingAction || !window.confirm('Remover esta pausa e liberar novamente o horário?')) return;
    setLoadingAction(true);
    setErrorMessage('');
    try {
      await removerPausaBloco(bloco.id, pausaId);
      await onUpdated?.('Pausa removida com sucesso.');
    } catch (error) {
      setErrorMessage(errorMessageOf(error, 'Não foi possível remover a pausa.'));
    } finally {
      setLoadingAction(false);
    }
  };

  const handleVerificarCancelamento = async () => {
    if (loadingAction) return;
    setLoadingAction(true);
    setErrorMessage('');
    try {
      const impacto = await obterImpactoCancelamentoBloco(bloco.id);
      setCancelImpacto(impacto);
    } catch (error) {
      setErrorMessage(errorMessageOf(error, 'Não foi possível verificar o impacto do cancelamento.'));
    } finally {
      setLoadingAction(false);
    }
  };

  const handleConfirmarCancelamentoBloco = async () => {
    if (loadingAction) return;
    setLoadingAction(true);
    setErrorMessage('');
    try {
      const result = await cancelarDisponibilidadeAgenda(bloco.id, motivoCancelamento.trim());
      await onUpdated?.(
        `Período cancelado. ${result.agendamentos_cancelados || 0} agendamento(s) cancelado(s).`,
        true,
      );
    } catch (error) {
      setErrorMessage(errorMessageOf(error, 'Não foi possível cancelar o período aberto.'));
    } finally {
      setLoadingAction(false);
    }
  };

  const renderListaImpacto = (agendamentos = []) => (
    <div className="max-h-40 overflow-y-auto border border-rose-200 rounded-xl bg-white divide-y divide-rose-100">
      {agendamentos.map((agd) => (
        <div key={agd.id} className="px-3 py-2 flex items-center justify-between gap-2 text-[11px]">
          <div className="min-w-0">
            <span className="font-mono font-bold text-rose-900 mr-2">{agd.hora_inicio}–{agd.hora_fim}</span>
            <span className="font-bold text-slate-900">{agd.paciente}</span>
          </div>
          <span className="text-[10px] font-semibold text-slate-600 shrink-0">
            {agd.parceria || 'Clínica (Particular)'}
          </span>
        </div>
      ))}
    </div>
  );

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-2xl max-h-[92vh] shadow-modal flex flex-col my-auto animate-fade-in text-xs overflow-hidden">
        {/* Header */}
        <div className="shrink-0 bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white p-4 sm:p-5 flex items-center justify-between border-b border-forest-700/60">
          <div className="flex items-center space-x-3">
            <div className="w-9 h-9 rounded-xl bg-forest-800 border border-forest-600 flex items-center justify-center text-amber-400">
              <MapPin className="w-4 h-4" />
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-amber-400 block">
                AGENDA ABERTA • {bloco.city}/{bloco.state}
              </span>
              <h3 className="font-bold text-sm tracking-tight text-white">
                Gerenciar Período e Pausas
              </h3>
              <p className="text-[11px] text-forest-200/80">
                {bloco.partnership ? `Exclusivo: ${bloco.partnership}` : 'Aberto para todas as óticas da cidade'}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            disabled={loadingAction}
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200/70 hover:text-white transition-colors"
            title="Fechar"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Body */}
        <div className="p-5 sm:p-6 space-y-4 overflow-y-auto flex-1">
          {/* Resumo */}
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 p-4 rounded-xl bg-slate-50/80 border border-slate-200/80">
            <div className="flex items-center gap-2.5">
              <User className="w-4 h-4 text-forest-700 shrink-0" />
              <div>
                <span className="text-[10px] font-bold uppercase text-slate-400 block">Profissional</span>
                <span className="font-bold text-slate-900">{bloco.doctor}</span>
              </div>
            </div>
            <div className="flex items-center gap-2.5">
              <Calendar className="w-4 h-4 text-forest-700 shrink-0" />
              <div>
                <span className="text-[10px] font-bold uppercase text-slate-400 block">Data e Horário</span>
                <span className="font-mono font-bold text-slate-900">
                  {formatDate(bloco.date)} • {bloco.startTime}–{bloco.endTime}
                </span>
              </div>
            </div>
            <div className="flex items-center gap-2.5">
              <Building2 className="w-4 h-4 text-forest-700 shrink-0" />
              <div>
                <span className="text-[10px] font-bold uppercase text-slate-400 block">Agendamentos Ativos</span>
                <span className="font-bold text-slate-900">{bloco.activeAppointmentsCount} paciente(s)</span>
              </div>
            </div>
          </div>

          {bloco.observations && (
            <div className="p-3 rounded-xl border border-slate-200 bg-white text-slate-700">
              <span className="font-bold text-slate-500 uppercase text-[10px] block mb-0.5">Observações</span>
              <p>{bloco.observations}</p>
            </div>
          )}

          {/* Pausas */}
          <div className="p-4 rounded-xl border border-slate-200/80 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <Clock className="w-4 h-4 text-forest-700" />
                <h4 className="font-bold text-slate-900">Pausas no Período ({bloco.pauses.length})</h4>
              </div>
              {canEdit && !showNewPausa && (
                <button
                  type="button"
                  onClick={() => { setShowNewPausa(true); setPausaImpacto(null); setCancelImpacto(null); setErrorMessage(''); }}
                  className="btn-secondary py-1 px-2.5 text-[11px]"
                >
                  <Plus className="w-3.5 h-3.5" />
                  <span>Nova Pausa</span>
                </button>
              )}
            </div>

            {bloco.pauses.length === 0 ? (
              <p className="text-slate-400 italic">Nenhuma pausa registrada neste bloco.</p>
            ) : (
              <div className="space-y-2">
                {bloco.pauses.map((pausa) => (
                  <div key={pausa.id} className="flex items-center justify-between p-2.5 rounded-xl bg-slate-50 border border-slate-200/70">
                    <div>
                      <span className="font-mono font-bold text-slate-900 mr-2">
                        {pausa.startTime} – {pausa.endTime}
                      </span>
                      <span className="text-slate-600">{pausa.reason || 'Intervalo de pausa'}</span>
                    </div>
                    {canEdit && (
                      <button
                        type="button"
                        onClick={() => handleRemoverPausa(pausa.id)}
                        disabled={loadingAction}
                        className="p-1.5 rounded-lg text-slate-400 hover:text-rose-600 hover:bg-rose-50 transition-colors"
                        title="Remover pausa"
                      >
                        <Trash2 className="w-3.5 h-3.5" />
                      </button>
                    )}
                  </div>
                ))}
              </div>
            )}

            {showNewPausa && canEdit && (
              <form onSubmit={handlePrepararPausa} className="p-3.5 rounded-xl border border-forest-200 bg-forest-50/40 space-y-3">
                <h5 className="font-bold text-forest-950">Adicionar Nova Pausa</h5>
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-2.5">
                  <div>
                    <label className="clinical-label">Início</label>
                    <input
                      type="time"
                      required
                      value={pausaForm.hora_inicio}
                      onChange={(e) => { setPausaForm((p) => ({ ...p, hora_inicio: e.target.value })); setPausaImpacto(null); }}
                      className="clinical-input font-mono"
                    />
                  </div>
                  <div>
                    <label className="clinical-label">Término</label>
                    <input
                      type="time"
                      required
                      value={pausaForm.hora_fim}
                      onChange={(e) => { setPausaForm((p) => ({ ...p, hora_fim: e.target.value })); setPausaImpacto(null); }}
                      className="clinical-input font-mono"
                    />
                  </div>
                  <div>
                    <label className="clinical-label">Motivo</label>
                    <input
                      type="text"
                      maxLength={200}
                      placeholder="Ex.: Almoço"
                      value={pausaForm.motivo}
                      onChange={(e) => setPausaForm((p) => ({ ...p, motivo: e.target.value }))}
                      className="clinical-input"
                    />
                  </div>
                </div>

                {pausaImpacto && pausaImpacto.total_afetados > 0 && (
                  <div className="p-3.5 rounded-xl border border-rose-300 bg-rose-50 space-y-2.5">
                    <div className="flex items-start gap-2 text-rose-900">
                      <AlertTriangle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
                      <div>
                        <p className="font-bold">
                          Atenção: {pausaImpacto.total_afetados} agendamento(s) serão cancelado(s) automaticamente!
                        </p>
                        <p className="text-[11px] text-rose-800">
                          As óticas vinculadas receberão uma notificação urgente no Portal do Parceiro.
                        </p>
                      </div>
                    </div>
                    {renderListaImpacto(pausaImpacto.agendamentos)}
                    {pausaImpacto.tem_em_atendimento ? (
                      <p className="text-[11px] font-bold text-rose-800">
                        Existe atendimento em andamento neste horário. Finalize-o antes de pausar.
                      </p>
                    ) : (
                      <div className="flex justify-end gap-2">
                        <button type="button" onClick={() => setPausaImpacto(null)} className="btn-secondary">
                          Voltar
                        </button>
                        <button
                          type="button"
                          onClick={handleConfirmarPausaComCancelamento}
                          disabled={loadingAction}
                          className="px-3.5 py-2 rounded-xl bg-rose-600 hover:bg-rose-700 text-white font-bold flex items-center gap-1.5"
                        >
                          {loadingAction && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                          <span>Confirmar Pausa e Cancelar Afetados</span>
                        </button>
                      </div>
                    )}
                  </div>
                )}

                {(!pausaImpacto || pausaImpacto.total_afetados === 0) && (
                  <div className="flex justify-end gap-2">
                    <button
                      type="button"
                      onClick={() => { setShowNewPausa(false); setPausaImpacto(null); }}
                      className="btn-secondary"
                      disabled={loadingAction}
                    >
                      Cancelar
                    </button>
                    <button type="submit" className="btn-primary" disabled={loadingAction}>
                      {loadingAction && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                      <span>Salvar Pausa</span>
                    </button>
                  </div>
                )}
              </form>
            )}
          </div>

          {/* Cancelar periodo */}
          {canEdit && (
            <div className="p-4 rounded-xl border border-rose-200 bg-rose-50/40 space-y-3">
              <div className="flex items-center justify-between gap-3">
                <div>
                  <h4 className="font-bold text-rose-950">Cancelar Período Aberto</h4>
                  <p className="text-[11px] text-rose-800/90">
                    Fecha a agenda deste dia/período, cancela automaticamente eventuais agendamentos e alerta as óticas afetadas.
                  </p>
                </div>
                {!cancelImpacto && (
                  <button
                    type="button"
                    onClick={handleVerificarCancelamento}
                    disabled={loadingAction}
                    className="px-3.5 py-2 rounded-xl border border-rose-300 bg-white hover:bg-rose-50 text-rose-800 font-bold shrink-0 flex items-center gap-1.5"
                  >
                    {loadingAction ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Ban className="w-3.5 h-3.5" />}
                    <span>Cancelar Período</span>
                  </button>
                )}
              </div>

              {cancelImpacto && (
                <div className="space-y-3 pt-2 border-t border-rose-200">
                  {cancelImpacto.total_afetados > 0 ? (
                    <>
                      <div className="flex items-start gap-2 text-rose-900">
                        <AlertTriangle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
                        <p className="font-bold">
                          {cancelImpacto.total_afetados} agendamento(s) serão cancelado(s) automaticamente e as óticas receberão alerta crítico:
                        </p>
                      </div>
                      {renderListaImpacto(cancelImpacto.agendamentos)}
                    </>
                  ) : (
                    <p className="font-semibold text-slate-700">
                      Nenhum agendamento ativo será afetado pelo cancelamento deste período.
                    </p>
                  )}

                  {!cancelImpacto.tem_em_atendimento ? (
                    <>
                      <div>
                        <label className="clinical-label">Motivo do cancelamento (opcional)</label>
                        <input
                          type="text"
                          maxLength={200}
                          placeholder="Ex.: Imprevisto de deslocamento"
                          value={motivoCancelamento}
                          onChange={(e) => setMotivoCancelamento(e.target.value)}
                          className="clinical-input"
                        />
                      </div>
                      <div className="flex justify-end gap-2">
                        <button type="button" onClick={() => setCancelImpacto(null)} className="btn-secondary" disabled={loadingAction}>
                          Voltar
                        </button>
                        <button
                          type="button"
                          onClick={handleConfirmarCancelamentoBloco}
                          disabled={loadingAction}
                          className="px-3.5 py-2 rounded-xl bg-rose-600 hover:bg-rose-700 text-white font-bold flex items-center gap-1.5"
                        >
                          {loadingAction && <Loader2 className="w-3.5 h-3.5 animate-spin" />}
                          <span>Confirmar Cancelamento do Período</span>
                        </button>
                      </div>
                    </>
                  ) : (
                    <p className="text-[11px] font-bold text-rose-800">
                      Existe atendimento em andamento neste bloco. Finalize-o antes de cancelar.
                    </p>
                  )}
                </div>
              )}
            </div>
          )}
        </div>

        <div className="shrink-0 p-4 bg-slate-50/80 border-t border-slate-200 space-y-3">
          {errorMessage && (
            <div className="p-3 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 flex items-start gap-2 font-semibold" role="alert">
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
              <span>{errorMessage}</span>
            </div>
          )}
          <div className="flex justify-end">
            <button type="button" onClick={onClose} className="btn-secondary" disabled={loadingAction}>
              Fechar
            </button>
          </div>
        </div>
      </div>
    </div>,
    document.body,
  );
}
