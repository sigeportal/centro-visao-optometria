import { useCallback, useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertCircle, Calendar, Check, Clock, Loader2, Lock, Save, User, X } from 'lucide-react';
import { usePartnerAuth } from '../../context/PartnerAuthContext';
import {
  atualizarAgendamentoPortal,
  listarDatasDisponiveisPortal,
  listarHorariosPortal,
} from '../../api/portalParceiro';
import { formatDate, formatPhone } from '../../utils/formatters';

function errorMessageOf(error, fallback) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || fallback;
}

export default function PartnerEditarAgendamentoModal({ agendamento, onClose, onSaved }) {
  const { profissionais, procedimentos } = usePartnerAuth();

  const [profissionalId, setProfissionalId] = useState('');
  const [procedimentoId, setProcedimentoId] = useState('');
  const [dataIso, setDataIso] = useState('');
  const [horaInicio, setHoraInicio] = useState('');
  const [observacao, setObservacao] = useState('');

  const [mesFiltro, setMesFiltro] = useState('');
  const [datasDisponiveis, setDatasDisponiveis] = useState([]);
  const [horariosData, setHorariosData] = useState({ blocos: [], slots: [] });
  const [loadingDatas, setLoadingDatas] = useState(false);
  const [loadingHorarios, setLoadingHorarios] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');

  useEffect(() => {
    if (!agendamento) return;
    const dt = agendamento.data || '';
    setProfissionalId(String(agendamento.profissional_id || profissionais[0]?.id || ''));
    setProcedimentoId(String(agendamento.procedimento_id || procedimentos[0]?.id || ''));
    setDataIso(dt);
    setMesFiltro(dt ? dt.slice(0, 7) : new Date().toISOString().slice(0, 7));
    setHoraInicio(agendamento.hora_inicio || '');
    setObservacao(agendamento.observacao || '');
    setError('');
  }, [agendamento, profissionais, procedimentos]);

  const loadDatas = useCallback(async (signal) => {
    if (!profissionalId || !procedimentoId || !mesFiltro) return;
    setLoadingDatas(true);
    try {
      const items = await listarDatasDisponiveisPortal(
        { profissional_id: profissionalId, procedimento_id: procedimentoId, mes: mesFiltro },
        { signal },
      );
      setDatasDisponiveis(items);
    } catch (err) {
      if (err?.code !== 'ERR_CANCELED') {
        setDatasDisponiveis([]);
      }
    } finally {
      if (!signal?.aborted) setLoadingDatas(false);
    }
  }, [profissionalId, procedimentoId, mesFiltro]);

  useEffect(() => {
    if (!agendamento) return undefined;
    const controller = new AbortController();
    loadDatas(controller.signal);
    return () => controller.abort();
  }, [agendamento, loadDatas]);

  const loadHorarios = useCallback(async (signal) => {
    if (!profissionalId || !procedimentoId || !dataIso) {
      setHorariosData({ blocos: [], slots: [] });
      return;
    }
    setLoadingHorarios(true);
    try {
      const res = await listarHorariosPortal(
        { profissional_id: profissionalId, procedimento_id: procedimentoId, data: dataIso },
        { signal },
      );
      setHorariosData(res);
    } catch (err) {
      if (err?.code !== 'ERR_CANCELED') {
        setHorariosData({ blocos: [], slots: [] });
        setError(errorMessageOf(err, 'Não foi possível carregar os horários desta data.'));
      }
    } finally {
      if (!signal?.aborted) setLoadingHorarios(false);
    }
  }, [agendamento, profissionalId, procedimentoId, dataIso]);

  useEffect(() => {
    if (!agendamento) return undefined;
    const controller = new AbortController();
    loadHorarios(controller.signal);
    return () => controller.abort();
  }, [agendamento, loadHorarios]);

  const selectableSlots = useMemo(() => {
    const slots = horariosData?.slots || [];
    return slots.filter((s) => {
      if (s.status === 'livre') return true;
      if (s.status === 'meu_agendamento' && Number(s.agendamento?.id) === Number(agendamento?.id)) {
        return true;
      }
      return false;
    });
  }, [horariosData, agendamento?.id]);

  if (!agendamento) return null;

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (saving) return;
    if (!profissionalId || !procedimentoId || !dataIso || !horaInicio) {
      setError('Selecione profissional, procedimento, data e horário disponíveis.');
      return;
    }

    setSaving(true);
    setError('');
    try {
      const updated = await atualizarAgendamentoPortal(agendamento.id, {
        profissional_id: Number(profissionalId),
        procedimento_id: Number(procedimentoId),
        data: dataIso,
        hora_inicio: horaInicio,
        observacao: observacao.trim(),
      });
      onSaved?.(updated);
      onClose?.();
    } catch (err) {
      setError(errorMessageOf(err, 'Não foi possível atualizar o agendamento.'));
      if (err?.response?.status === 409) {
        loadHorarios();
        loadDatas();
      }
    } finally {
      setSaving(false);
    }
  };

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-2xl shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 py-4 flex items-center justify-between">
          <div>
            <span className="text-[10px] font-bold uppercase tracking-wider text-amber-300 block">
              Reagendar / Editar Horário
            </span>
            <h3 className="font-bold text-sm text-white">Editar Agendamento #{agendamento.id}</h3>
          </div>
          <button type="button" onClick={onClose} className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200 hover:text-white">
            <X className="w-5 h-5" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="p-5 space-y-4 max-h-[78vh] overflow-y-auto">
          {error && (
            <div className="p-3 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 font-semibold flex items-start gap-2">
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
              <span>{error}</span>
            </div>
          )}

          {/* Dados do paciente em somente leitura */}
          <div className="p-3 rounded-xl bg-slate-50 border border-slate-200/80 flex flex-wrap items-center justify-between gap-2">
            <div className="flex items-center gap-2">
              <User className="w-4 h-4 text-forest-700" />
              <div>
                <p className="font-bold text-slate-900">{agendamento.paciente?.nome}</p>
                <p className="text-[11px] text-slate-500 font-mono">
                  {agendamento.paciente?.cpf}
                  {agendamento.paciente?.celular ? ` • ${formatPhone(agendamento.paciente.celular)}` : ''}
                </p>
              </div>
            </div>
            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full bg-slate-200/80 text-slate-700 text-[10px] font-bold">
              <Lock className="w-3 h-3" />
              Paciente somente leitura
            </span>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="clinical-label">Profissional</label>
              <select
                value={profissionalId}
                onChange={(e) => {
                  setProfissionalId(e.target.value);
                  setHoraInicio('');
                }}
                className="clinical-input font-semibold"
              >
                {profissionais.map((p) => (
                  <option key={p.id} value={p.id}>{p.nome}</option>
                ))}
              </select>
            </div>
            <div>
              <label className="clinical-label">Procedimento</label>
              <select
                value={procedimentoId}
                onChange={(e) => {
                  setProcedimentoId(e.target.value);
                  setHoraInicio('');
                }}
                className="clinical-input font-semibold"
              >
                {procedimentos.map((proc) => (
                  <option key={proc.id} value={proc.id}>
                    {proc.nome} ({proc.duracao_minutos} min)
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="clinical-label">Mês de Consulta</label>
              <input
                type="month"
                value={mesFiltro}
                onChange={(e) => setMesFiltro(e.target.value)}
                className="clinical-input font-mono"
              />
            </div>
            <div>
              <label className="clinical-label flex items-center justify-between">
                <span>Dia Aberto</span>
                {loadingDatas && <Loader2 className="w-3 h-3 animate-spin text-forest-700" />}
              </label>
              <select
                value={dataIso}
                onChange={(e) => {
                  setDataIso(e.target.value);
                  setHoraInicio('');
                }}
                className="clinical-input font-mono font-semibold"
              >
                {!datasDisponiveis.some((d) => d.data === dataIso) && dataIso && (
                  <option value={dataIso}>{formatDate(dataIso)} (atual)</option>
                )}
                {datasDisponiveis.filter((d) => !d.passada || d.data === dataIso).map((d) => (
                  <option key={d.data} value={d.data}>
                    {formatDate(d.data)} — {d.cidade}/{d.estado} ({d.horarios_livres} liv.)
                  </option>
                ))}
              </select>
            </div>
          </div>

          <div className="space-y-2">
            <div className="flex items-center justify-between">
              <label className="clinical-label flex items-center gap-1.5 mb-0">
                <Clock className="w-3.5 h-3.5 text-forest-700" />
                <span>Horários Disponíveis ({formatDate(dataIso)})</span>
              </label>
              {loadingHorarios && <Loader2 className="w-3.5 h-3.5 animate-spin text-forest-700" />}
            </div>

            {selectableSlots.length === 0 ? (
              <div className="p-3 rounded-xl bg-amber-50 border border-amber-200 text-amber-900 font-medium flex items-center gap-2">
                <Calendar className="w-4 h-4 shrink-0" />
                <span>Nenhum horário disponível neste dia para a combinação selecionada.</span>
              </div>
            ) : (
              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2 max-h-44 overflow-y-auto p-1">
                {selectableSlots.map((slot, idx) => {
                  const isOwn = slot.status === 'meu_agendamento';
                  const selected = horaInicio === slot.hora_inicio;
                  return (
                    <button
                      type="button"
                      key={`${slot.hora_inicio}-${idx}`}
                      onClick={() => setHoraInicio(slot.hora_inicio)}
                      className={`px-2.5 py-2 rounded-xl border font-mono text-xs font-bold flex items-center justify-between transition-all ${
                        selected
                          ? 'bg-forest-800 text-white border-forest-900 shadow-sm'
                          : isOwn
                            ? 'bg-forest-50 text-forest-900 border-forest-300 hover:bg-forest-100'
                            : 'bg-white text-slate-800 border-emerald-300 hover:bg-emerald-50'
                      }`}
                    >
                      <span>{slot.hora_inicio}</span>
                      {selected ? (
                        <Check className="w-3.5 h-3.5 text-amber-300" />
                      ) : (
                        <span className="text-[9px] font-sans uppercase opacity-75">
                          {isOwn ? 'Atual' : 'Livre'}
                        </span>
                      )}
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          <div>
            <label className="clinical-label">Observações do Agendamento</label>
            <textarea
              rows={2}
              maxLength={500}
              value={observacao}
              onChange={(e) => setObservacao(e.target.value)}
              placeholder="Observações operacionais para o atendimento..."
              className="w-full px-3.5 py-2 bg-white border border-slate-200 rounded-xl font-medium text-slate-900 outline-none focus:border-forest-700 text-xs"
            />
          </div>

          <div className="pt-3 border-t border-slate-200 flex justify-end gap-2">
            <button type="button" onClick={onClose} disabled={saving} className="btn-secondary">
              Cancelar
            </button>
            <button type="submit" disabled={saving || !horaInicio} className="btn-primary">
              {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Save className="w-4 h-4" />}
              <span>{saving ? 'Salvando...' : 'Salvar Alterações'}</span>
            </button>
          </div>
        </form>
      </div>
    </div>,
    document.body,
  );
}
