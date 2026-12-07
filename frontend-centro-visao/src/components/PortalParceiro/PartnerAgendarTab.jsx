import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  AlertCircle,
  Calendar as CalendarIcon,
  Camera,
  Check,
  CheckCircle2,
  ChevronLeft,
  ChevronRight,
  Clock,
  Loader2,
  Lock,
  MapPin,
  Search,
  Upload,
  User,
  UserPlus,
  X,
} from 'lucide-react';
import { usePartnerAuth } from '../../context/PartnerAuthContext';
import {
  buscarPacienteCpfPortal,
  cadastrarPacientePortal,
  criarAgendamentoPortal,
  listarDatasDisponiveisPortal,
  listarHorariosPortal,
  resolvePortalAssetUrl,
} from '../../api/portalParceiro';
import { formatCPF, formatDate, formatPhone } from '../../utils/formatters';
import { compressImage } from '../../utils/imageCompressor';
import CameraCaptureModal from '../Common/CameraCaptureModal';
import PartnerAgendamentoQuickModal from './PartnerAgendamentoQuickModal';
import PartnerEditarAgendamentoModal from './PartnerEditarAgendamentoModal';
import PartnerCancelarAgendamentoModal from './PartnerCancelarAgendamentoModal';
import PartnerReceitaOculosModal from './PartnerReceitaOculosModal';

function errorMessageOf(error, fallback) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || fallback;
}

function monthKey(date) {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`;
}

function buildCalendarCells(year, month) {
  const firstDay = new Date(year, month, 1);
  const startWeekday = firstDay.getDay(); // 0=Dom .. 6=Sab
  const daysInMonth = new Date(year, month + 1, 0).getDate();
  const cells = [];
  for (let i = 0; i < startWeekday; i += 1) cells.push(null);
  for (let d = 1; d <= daysInMonth; d += 1) {
    const iso = `${year}-${String(month + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
    cells.push({ day: d, iso });
  }
  return cells;
}

const WEEK_LABELS = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

const EMPTY_NEW_PATIENT = {
  nome: '',
  celular: '',
  data_nascimento: '',
  email: '',
  foto: '',
};

export default function PartnerAgendarTab({ onAgendamentoConcluido }) {
  const { profissionais, procedimentos, parceria } = usePartnerAuth();

  const [step, setStep] = useState(1); // 1=Horario, 2=Paciente, 3=Revisao, 4=Sucesso
  const [profissionalId, setProfissionalId] = useState(() => (profissionais[0]?.id ? String(profissionais[0].id) : ''));
  const [procedimentoId, setProcedimentoId] = useState(() => (procedimentos[0]?.id ? String(procedimentos[0].id) : ''));

  const [calendarMonth, setCalendarMonth] = useState(() => {
    const now = new Date();
    return new Date(now.getFullYear(), now.getMonth(), 1);
  });
  const [datasDisponiveis, setDatasDisponiveis] = useState([]);
  const [loadingDatas, setLoadingDatas] = useState(false);

  const [selectedDate, setSelectedDate] = useState('');
  const [horariosData, setHorariosData] = useState({ blocos: [], slots: [] });
  const [loadingHorarios, setLoadingHorarios] = useState(false);
  const [selectedSlot, setSelectedSlot] = useState(null);
  const [quickAgendamentoId, setQuickAgendamentoId] = useState(null);
  const [quickRefreshKey, setQuickRefreshKey] = useState(0);
  const [editingAgendamento, setEditingAgendamento] = useState(null);
  const [cancelingAgendamento, setCancelingAgendamento] = useState(null);
  const [receitaAgendamentoId, setReceitaAgendamentoId] = useState(null);

  // Etapa 2 — Paciente (CPF obrigatorio)
  const [cpfInput, setCpfInput] = useState('');
  const [searchingCpf, setSearchingCpf] = useState(false);
  const [cpfResult, setCpfResult] = useState(null); // { mode: 'found'|'new', paciente?: ... }
  const [newPatient, setNewPatient] = useState(EMPTY_NEW_PATIENT);
  const [observacao, setObservacao] = useState('');
  const [cameraOpen, setCameraOpen] = useState(false);
  const fileInputRef = useRef(null);

  // Etapa 3 / Submit
  const [submitting, setSubmitting] = useState(false);
  const [createdAppointment, setCreatedAppointment] = useState(null);
  const [errorMessage, setErrorMessage] = useState('');

  useEffect(() => {
    if (!profissionalId && profissionais.length > 0) {
      setProfissionalId(String(profissionais[0].id));
    }
    if (!procedimentoId && procedimentos.length > 0) {
      setProcedimentoId(String(procedimentos[0].id));
    }
  }, [profissionais, procedimentos, profissionalId, procedimentoId]);

  const loadDatas = useCallback(async (signal) => {
    if (!profissionalId || !procedimentoId) {
      setDatasDisponiveis([]);
      return;
    }
    setLoadingDatas(true);
    setErrorMessage('');
    try {
      const items = await listarDatasDisponiveisPortal(
        {
          profissional_id: profissionalId,
          procedimento_id: procedimentoId,
          mes: monthKey(calendarMonth),
        },
        { signal },
      );
      setDatasDisponiveis(items);
    } catch (error) {
      if (error?.code !== 'ERR_CANCELED') {
        setDatasDisponiveis([]);
        setErrorMessage(errorMessageOf(error, 'Não foi possível consultar as datas disponíveis.'));
      }
    } finally {
      if (!signal?.aborted) setLoadingDatas(false);
    }
  }, [profissionalId, procedimentoId, calendarMonth]);

  useEffect(() => {
    const controller = new AbortController();
    loadDatas(controller.signal);
    return () => controller.abort();
  }, [loadDatas]);

  const loadHorarios = useCallback(async (dateIso, signal) => {
    if (!profissionalId || !procedimentoId || !dateIso) {
      setHorariosData({ blocos: [], slots: [] });
      return;
    }
    setLoadingHorarios(true);
    setErrorMessage('');
    try {
      const data = await listarHorariosPortal(
        {
          profissional_id: profissionalId,
          procedimento_id: procedimentoId,
          data: dateIso,
        },
        { signal },
      );
      setHorariosData(data);
    } catch (error) {
      if (error?.code !== 'ERR_CANCELED') {
        setHorariosData({ blocos: [], slots: [] });
        setErrorMessage(errorMessageOf(error, 'Não foi possível carregar os horários do dia.'));
      }
    } finally {
      if (!signal?.aborted) setLoadingHorarios(false);
    }
  }, [profissionalId, procedimentoId]);

  useEffect(() => {
    if (!selectedDate) return undefined;
    const controller = new AbortController();
    loadHorarios(selectedDate, controller.signal);
    return () => controller.abort();
  }, [selectedDate, loadHorarios]);

  const datasMap = useMemo(() => {
    const map = new Map();
    datasDisponiveis.forEach((d) => map.set(d.data, d));
    return map;
  }, [datasDisponiveis]);

  const calendarCells = useMemo(
    () => buildCalendarCells(calendarMonth.getFullYear(), calendarMonth.getMonth()),
    [calendarMonth],
  );

  const monthTitle = useMemo(
    () => new Intl.DateTimeFormat('pt-BR', { month: 'long', year: 'numeric' }).format(calendarMonth),
    [calendarMonth],
  );

  const selectedProfissional = profissionais.find((p) => String(p.id) === String(profissionalId));
  const selectedProcedimento = procedimentos.find((p) => String(p.id) === String(procedimentoId));

  const handleSelectDate = (iso) => {
    setSelectedDate(iso);
    setSelectedSlot(null);
    setErrorMessage('');
  };

  const handleSelectSlot = (slot) => {
    if (slot.status === 'meu_agendamento' && slot.agendamento?.id) {
      setQuickAgendamentoId(slot.agendamento.id);
      return;
    }
    if (slot.status !== 'livre') return;
    setSelectedSlot(slot);
    setErrorMessage('');
    setStep(2);
  };

  const handleSearchCpf = async (event) => {
    event?.preventDefault();
    const digits = cpfInput.replace(/\D/g, '');
    if (digits.length !== 11) {
      setErrorMessage('Informe os 11 dígitos do CPF para pesquisar.');
      return;
    }
    setSearchingCpf(true);
    setErrorMessage('');
    try {
      const res = await buscarPacienteCpfPortal(digits);
      if (res.encontrado && res.paciente) {
        setCpfResult({ mode: 'found', paciente: res.paciente });
      } else {
        setCpfResult({ mode: 'new' });
        setNewPatient(EMPTY_NEW_PATIENT);
      }
    } catch (error) {
      setCpfResult(null);
      setErrorMessage(errorMessageOf(error, 'Erro ao buscar CPF.'));
    } finally {
      setSearchingCpf(false);
    }
  };

  const handleUploadPhoto = async (event) => {
    const file = event.target.files?.[0];
    event.target.value = '';
    if (!file) return;
    try {
      const compressed = await compressImage(file, {
        maxSize: 400,
        quality: 0.85,
        preferredMimeType: 'image/webp',
      });
      setNewPatient((prev) => ({ ...prev, foto: compressed.dataUrl }));
      setErrorMessage('');
    } catch (error) {
      setErrorMessage(error?.message || 'Não foi possível processar a imagem selecionada.');
    }
  };

  const canProceedToReview = useMemo(() => {
    if (!cpfResult) return false;
    if (cpfResult.mode === 'found') return Boolean(cpfResult.paciente?.id);
    return Boolean(
      cpfInput.replace(/\D/g, '').length === 11
      && newPatient.nome.trim()
      && newPatient.celular.trim()
      && newPatient.data_nascimento,
    );
  }, [cpfResult, cpfInput, newPatient]);

  const handleConfirmAgendamento = async () => {
    if (submitting || !selectedSlot || !selectedDate) return;
    setSubmitting(true);
    setErrorMessage('');

    try {
      let pacienteId = cpfResult?.paciente?.id;

      if (cpfResult?.mode === 'new') {
        const cadRes = await cadastrarPacientePortal({
          cpf: cpfInput.replace(/\D/g, ''),
          nome: newPatient.nome.trim(),
          celular: newPatient.celular.trim(),
          data_nascimento: newPatient.data_nascimento,
          email: newPatient.email.trim(),
          foto: newPatient.foto || '',
        });
        pacienteId = cadRes.paciente?.id;
      }

      if (!pacienteId) {
        throw new Error('Não foi possível identificar o paciente para o agendamento.');
      }

      const agd = await criarAgendamentoPortal({
        paciente_id: Number(pacienteId),
        profissional_id: Number(profissionalId),
        procedimento_id: Number(procedimentoId),
        data: selectedDate,
        hora_inicio: selectedSlot.hora_inicio,
        observacao: observacao.trim(),
      });

      setCreatedAppointment(agd);
      setStep(4);
      onAgendamentoConcluido?.();
    } catch (error) {
      const msg = errorMessageOf(error, 'Não foi possível concluir o agendamento.');
      setErrorMessage(msg);
      if (error?.response?.status === 409) {
        setStep(1);
        setSelectedSlot(null);
        await loadHorarios(selectedDate);
        await loadDatas();
      }
    } finally {
      setSubmitting(false);
    }
  };

  const handleResetFlow = () => {
    setStep(1);
    setSelectedSlot(null);
    setCpfInput('');
    setCpfResult(null);
    setNewPatient(EMPTY_NEW_PATIENT);
    setObservacao('');
    setCreatedAppointment(null);
    setErrorMessage('');
    loadDatas();
    if (selectedDate) loadHorarios(selectedDate);
  };

  if (profissionais.length === 0 || procedimentos.length === 0) {
    return (
      <div className="clinical-panel p-8 text-center space-y-2">
        <AlertCircle className="w-8 h-8 text-amber-500 mx-auto" />
        <h3 className="font-bold text-sm text-slate-900">Configuração pendente na clínica</h3>
        <p className="text-xs text-slate-500 max-w-md mx-auto">
          Sua ótica ainda não possui profissionais ou procedimentos habilitados para agendamento no Portal do Parceiro.
          Entre em contato com a equipe do Centro Visão.
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {/* Stepper */}
      <div className="clinical-panel p-3.5 sm:p-4 flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-2 sm:gap-4 text-xs">
          {[
            [1, '1. Data e Horário'],
            [2, '2. Paciente (CPF)'],
            [3, '3. Confirmar'],
          ].map(([num, label]) => {
            const active = step === num;
            const done = step > num;
            return (
              <div key={num} className="flex items-center gap-2">
                <span className={`w-6 h-6 rounded-full flex items-center justify-center font-bold text-[11px] ${
                  done
                    ? 'bg-emerald-600 text-white'
                    : active
                      ? 'bg-forest-800 text-white'
                      : 'bg-slate-100 text-slate-500 border border-slate-200'
                }`}>
                  {done ? <Check className="w-3.5 h-3.5" /> : num}
                </span>
                <span className={`font-bold ${active ? 'text-forest-950' : done ? 'text-emerald-700' : 'text-slate-400'}`}>
                  {label}
                </span>
              </div>
            );
          })}
        </div>

        <div className="text-[11px] text-slate-500 flex items-center gap-1.5 font-medium">
          <MapPin className="w-3.5 h-3.5 text-emerald-700" />
          <span>Agendas abertas para: <strong className="text-slate-800">{parceria?.cidade}/{parceria?.estado}</strong></span>
        </div>
      </div>

      {errorMessage && (
        <div className="p-3.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 flex items-start gap-2 text-xs font-semibold" role="alert">
          <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
          <span>{errorMessage}</span>
        </div>
      )}

      {/* STEP 1 */}
      {step === 1 && (
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-4">
          {/* Esquerda: Profissional, Procedimento & Calendario */}
          <div className="lg:col-span-5 space-y-4">
            <div className="clinical-panel p-4 space-y-3">
              <div>
                <label className="clinical-label">Profissional</label>
                <select
                  value={profissionalId}
                  onChange={(e) => {
                    setProfissionalId(e.target.value);
                    setSelectedDate('');
                    setSelectedSlot(null);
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
                    setSelectedSlot(null);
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

            <div className="clinical-panel p-4 space-y-3">
              <div className="flex items-center justify-between">
                <button
                  type="button"
                  onClick={() => setCalendarMonth((d) => new Date(d.getFullYear(), d.getMonth() - 1, 1))}
                  className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-50 text-slate-700"
                  title="Mês anterior"
                >
                  <ChevronLeft className="w-4 h-4" />
                </button>
                <div className="flex items-center gap-1.5 font-bold text-slate-900 capitalize text-xs">
                  <CalendarIcon className="w-4 h-4 text-forest-700" />
                  <span>{monthTitle}</span>
                  {loadingDatas && <Loader2 className="w-3.5 h-3.5 animate-spin text-forest-700" />}
                </div>
                <button
                  type="button"
                  onClick={() => setCalendarMonth((d) => new Date(d.getFullYear(), d.getMonth() + 1, 1))}
                  className="p-1.5 rounded-lg border border-slate-200 hover:bg-slate-50 text-slate-700"
                  title="Próximo mês"
                >
                  <ChevronRight className="w-4 h-4" />
                </button>
              </div>

              <div className="grid grid-cols-7 gap-1 text-center">
                {WEEK_LABELS.map((w) => (
                  <div key={w} className="text-[10px] font-bold text-slate-400 uppercase py-1">
                    {w}
                  </div>
                ))}
                {calendarCells.map((cell, idx) => {
                  if (!cell) return <div key={`empty-${idx}`} />;
                  const info = datasMap.get(cell.iso);
                  const isOpenDay = Boolean(info && !info.passada);
                  const isSelected = selectedDate === cell.iso;
                  const hasVagas = Number(info?.horarios_livres || 0) > 0;

                  return (
                    <button
                      type="button"
                      key={cell.iso}
                      disabled={!isOpenDay}
                      onClick={() => handleSelectDate(cell.iso)}
                      title={
                        info
                          ? `${info.cidade}/${info.estado} • ${info.horarios_livres} vaga(s) livre(s)`
                          : 'Sem agenda aberta nesta data'
                      }
                      className={`h-11 rounded-xl border text-xs font-bold flex flex-col items-center justify-center transition-all ${
                        isSelected
                          ? 'bg-forest-800 text-white border-forest-900 shadow-sm'
                          : isOpenDay
                            ? hasVagas
                              ? 'bg-emerald-50 text-emerald-950 border-emerald-300 hover:bg-emerald-100 cursor-pointer'
                              : 'bg-amber-50 text-amber-900 border-amber-300 hover:bg-amber-100 cursor-pointer'
                            : 'bg-slate-50/60 text-slate-300 border-slate-100 cursor-not-allowed'
                      }`}
                    >
                      <span>{cell.day}</span>
                      {info && !info.passada && (
                        <span className={`text-[8.5px] font-mono leading-none mt-0.5 ${isSelected ? 'text-amber-300' : 'text-emerald-700'}`}>
                          {info.horarios_livres} liv.
                        </span>
                      )}
                    </button>
                  );
                })}
              </div>

              <div className="pt-2 border-t border-slate-100 flex flex-wrap gap-3 text-[10.5px] text-slate-500">
                <span className="flex items-center gap-1"><span className="w-2.5 h-2.5 rounded bg-emerald-200 border border-emerald-400" />Dia aberto com vagas</span>
                <span className="flex items-center gap-1"><span className="w-2.5 h-2.5 rounded bg-slate-100 border border-slate-200" />Indisponível</span>
              </div>
            </div>
          </div>

          {/* Direita: Grade de Horarios */}
          <div className="lg:col-span-7 clinical-panel p-4 sm:p-5 space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pb-3 border-b border-slate-100">
              <div>
                <h3 className="font-bold text-sm text-slate-900">
                  {selectedDate ? `Horários disponíveis em ${formatDate(selectedDate)}` : 'Selecione um dia aberto no calendário'}
                </h3>
                <p className="text-[11px] text-slate-500 mt-0.5">
                  {selectedProcedimento
                    ? `Duração configurada: ${selectedProcedimento.duracao_minutos} minutos por atendimento.`
                    : 'Escolha um procedimento.'}
                </p>
              </div>
              {horariosData?.blocos?.length > 0 && (
                <div className="flex flex-wrap gap-1.5">
                  {horariosData.blocos.map((b) => (
                    <span key={b.id} className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-emerald-50 border border-emerald-200 text-emerald-900 text-[10.5px] font-bold">
                      <MapPin className="w-3 h-3" />
                      {b.hora_inicio}–{b.hora_fim} ({b.cidade}/{b.estado}{b.exclusivo ? ' • Exclusivo' : ''})
                    </span>
                  ))}
                </div>
              )}
            </div>

            {!selectedDate ? (
              <div className="py-16 text-center text-slate-400 space-y-2">
                <CalendarIcon className="w-9 h-9 mx-auto opacity-40" />
                <p className="font-semibold">Clique em uma data destacada em verde no calendário ao lado.</p>
              </div>
            ) : loadingHorarios ? (
              <div className="py-16 flex justify-center items-center gap-2 text-slate-600 font-semibold">
                <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
                <span>Carregando grade de horários...</span>
              </div>
            ) : (horariosData?.slots || []).length === 0 ? (
              <div className="py-14 text-center text-slate-400">
                <p className="font-semibold">Nenhum horário disponível para o procedimento selecionado neste dia.</p>
              </div>
            ) : (
              <div className="space-y-3">
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                  {horariosData.slots.map((slot, idx) => {
                    if (slot.status === 'livre') {
                      return (
                        <button
                          type="button"
                          key={`${slot.disponibilidade_id}-${slot.hora_inicio}-${idx}`}
                          onClick={() => handleSelectSlot(slot)}
                          className="p-3 rounded-xl border border-emerald-300 bg-white hover:bg-emerald-50 hover:border-emerald-500 text-left flex items-center justify-between gap-2 shadow-hairline transition-all cursor-pointer"
                        >
                          <div className="flex items-center gap-2.5">
                            <span className="font-mono font-extrabold text-sm text-forest-900">
                              {slot.hora_inicio}
                            </span>
                            <span className="text-[11px] font-mono text-slate-400">às {slot.hora_fim}</span>
                          </div>
                          <span className="px-2.5 py-0.5 rounded-full bg-emerald-100 text-emerald-800 text-[10px] font-bold">
                            Livre • Agendar
                          </span>
                        </button>
                      );
                    }

                    if (slot.status === 'meu_agendamento') {
                      return (
                        <button
                          type="button"
                          key={`${slot.disponibilidade_id}-${slot.hora_inicio}-${idx}`}
                          onClick={() => handleSelectSlot(slot)}
                          title="Clique para visualizar os detalhes deste agendamento da sua ótica"
                          className="p-3 rounded-xl border border-forest-300 bg-forest-50/80 shadow-inner text-left flex items-center justify-between gap-2 hover:bg-forest-100 transition-colors cursor-pointer"
                        >
                          <div className="min-w-0">
                            <div className="flex items-center gap-2">
                              <span className="font-mono font-extrabold text-sm text-forest-950">
                                {slot.hora_inicio}
                              </span>
                              <span className="text-[10px] font-bold uppercase text-forest-700 bg-white px-1.5 py-0.5 rounded border border-forest-200">
                                Seu agendamento
                              </span>
                            </div>
                            <span className="block text-[11px] font-bold text-slate-800 truncate mt-0.5">
                              {slot.agendamento?.paciente}
                            </span>
                          </div>
                          <span className="text-[10px] font-bold text-forest-800 shrink-0 underline">
                            Detalhes
                          </span>
                        </button>
                      );
                    }

                    if (slot.status === 'pausa') {
                      return (
                        <div
                          key={`${slot.disponibilidade_id}-${slot.hora_inicio}-${idx}`}
                          className="p-3 rounded-xl border border-slate-200 bg-slate-100 text-slate-500 flex items-center justify-between gap-2 cursor-not-allowed"
                        >
                          <div className="flex items-center gap-2">
                            <Clock className="w-3.5 h-3.5 text-slate-400" />
                            <span className="font-mono font-bold text-xs">{slot.hora_inicio}–{slot.hora_fim}</span>
                          </div>
                          <span className="text-[10.5px] font-semibold truncate">
                            Pausa{slot.motivo ? ` • ${slot.motivo}` : ''}
                          </span>
                        </div>
                      );
                    }

                    // status === 'ocupado' (outra otica / clinica — baixo relevo sem detalhes)
                    return (
                      <div
                        key={`${slot.disponibilidade_id}-${slot.hora_inicio}-${idx}`}
                        className="p-3 rounded-xl border border-slate-200 bg-slate-100/90 shadow-inner text-slate-400 flex items-center justify-between gap-2 cursor-not-allowed select-none"
                      >
                        <div className="flex items-center gap-2">
                          <Lock className="w-3.5 h-3.5 text-slate-400" />
                          <span className="font-mono font-bold text-xs">{slot.hora_inicio}–{slot.hora_fim}</span>
                        </div>
                        <span className="text-[10.5px] font-bold uppercase tracking-wider">Ocupado</span>
                      </div>
                    );
                  })}
                </div>
              </div>
            )}
          </div>
        </div>
      )}

      {/* STEP 2 — PACIENTE (CPF OBRIGATORIO) */}
      {step === 2 && selectedSlot && (
        <div className="clinical-panel p-5 sm:p-6 space-y-5 max-w-3xl mx-auto">
          <div className="flex flex-wrap items-center justify-between gap-2 pb-3 border-b border-slate-100">
            <div>
              <h3 className="font-bold text-sm text-slate-900">Identificar ou Cadastrar Paciente</h3>
              <p className="text-[11px] text-slate-500">
                Horário selecionado: <strong className="text-forest-900 font-mono">{formatDate(selectedDate)} das {selectedSlot.hora_inicio} às {selectedSlot.hora_fim}</strong>
              </p>
            </div>
            <button
              type="button"
              onClick={() => { setStep(1); setErrorMessage(''); }}
              className="btn-secondary"
            >
              Alterar Horário
            </button>
          </div>

          <form onSubmit={handleSearchCpf} className="space-y-2">
            <label className="clinical-label">CPF do Paciente <span className="text-rose-500">*</span></label>
            <div className="flex flex-col sm:flex-row gap-2">
              <input
                type="text"
                maxLength={14}
                placeholder="000.000.000-00"
                value={cpfInput}
                onChange={(e) => {
                  setCpfInput(formatCPF(e.target.value));
                  setCpfResult(null);
                  setErrorMessage('');
                }}
                className="clinical-input font-mono font-bold flex-1"
              />
              <button type="submit" disabled={searchingCpf} className="btn-primary shrink-0">
                {searchingCpf ? <Loader2 className="w-4 h-4 animate-spin" /> : <Search className="w-4 h-4" />}
                <span>Buscar por CPF</span>
              </button>
            </div>
            <p className="text-[11px] text-slate-400">
              A busca é feita exclusivamente pelo CPF exato. Se o paciente já possuir cadastro na clínica, seus dados básicos serão carregados em modo somente leitura.
            </p>
          </form>

          {cpfResult?.mode === 'found' && cpfResult.paciente && (
            <div className="p-4 rounded-xl border border-emerald-200 bg-emerald-50/40 space-y-3">
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3">
                  {cpfResult.paciente.foto_url ? (
                    <img
                      src={resolvePortalAssetUrl(cpfResult.paciente.foto_url)}
                      alt={cpfResult.paciente.nome}
                      className="w-12 h-12 rounded-xl object-cover border border-emerald-200"
                    />
                  ) : (
                    <div className="w-12 h-12 rounded-xl bg-emerald-100 text-emerald-800 flex items-center justify-center font-bold">
                      <User className="w-5 h-5" />
                    </div>
                  )}
                  <div>
                    <span className="text-[10px] font-bold uppercase text-emerald-700 block">Paciente Encontrado (Somente Leitura)</span>
                    <h4 className="font-bold text-sm text-slate-900">{cpfResult.paciente.nome}</h4>
                    <p className="text-[11px] font-mono text-slate-600">{cpfResult.paciente.cpf}</p>
                  </div>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-2 border-t border-emerald-200/60 text-xs">
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Celular / WhatsApp</span>
                  <span className="font-semibold text-slate-800">{cpfResult.paciente.celular ? formatPhone(cpfResult.paciente.celular) : '—'}</span>
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Nascimento</span>
                  <span className="font-semibold text-slate-800">{cpfResult.paciente.data_nascimento ? formatDate(cpfResult.paciente.data_nascimento) : '—'}</span>
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">E-mail</span>
                  <span className="font-semibold text-slate-800 truncate block">{cpfResult.paciente.email || '—'}</span>
                </div>
              </div>

              <p className="text-[11px] text-slate-500 italic">
                Caso algum dado cadastral precise ser atualizado, solicite à recepção do Centro Visão.
              </p>
            </div>
          )}

          {cpfResult?.mode === 'new' && (
            <div className="p-4 rounded-xl border border-slate-200 bg-slate-50/70 space-y-4">
              <div className="flex items-center gap-2 text-forest-900">
                <UserPlus className="w-4 h-4 text-forest-700" />
                <h4 className="font-bold text-xs">Novo Paciente — Cadastro Simplificado</h4>
              </div>

              {/* Foto */}
              <div className="flex flex-wrap items-center gap-3 p-3 rounded-xl bg-white border border-slate-200/80">
                {newPatient.foto ? (
                  <div className="relative">
                    <img src={newPatient.foto} alt="Foto do paciente" className="w-16 h-16 rounded-xl object-cover border border-slate-200" />
                    <button
                      type="button"
                      onClick={() => setNewPatient((p) => ({ ...p, foto: '' }))}
                      className="absolute -top-1.5 -right-1.5 w-5 h-5 rounded-full bg-rose-600 text-white flex items-center justify-center shadow"
                      title="Remover foto"
                    >
                      <X className="w-3 h-3" />
                    </button>
                  </div>
                ) : (
                  <div className="w-16 h-16 rounded-xl bg-slate-100 border border-dashed border-slate-300 flex items-center justify-center text-slate-400">
                    <User className="w-6 h-6" />
                  </div>
                )}

                <div className="space-y-1.5">
                  <span className="block font-bold text-slate-800">Foto do Paciente (opcional)</span>
                  <div className="flex flex-wrap gap-2">
                    <button
                      type="button"
                      onClick={() => setCameraOpen(true)}
                      className="btn-secondary py-1 px-2.5 text-[11px]"
                    >
                      <Camera className="w-3.5 h-3.5" />
                      <span>Tirar Foto</span>
                    </button>
                    <button
                      type="button"
                      onClick={() => fileInputRef.current?.click()}
                      className="btn-secondary py-1 px-2.5 text-[11px]"
                    >
                      <Upload className="w-3.5 h-3.5" />
                      <span>Enviar Arquivo</span>
                    </button>
                    <input
                      ref={fileInputRef}
                      type="file"
                      accept="image/*"
                      onChange={handleUploadPhoto}
                      className="hidden"
                    />
                  </div>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                <div className="sm:col-span-2">
                  <label className="clinical-label">Nome Completo <span className="text-rose-500">*</span></label>
                  <input
                    type="text"
                    required
                    maxLength={150}
                    value={newPatient.nome}
                    onChange={(e) => setNewPatient((p) => ({ ...p, nome: e.target.value }))}
                    className="clinical-input font-semibold"
                  />
                </div>
                <div>
                  <label className="clinical-label">Celular / WhatsApp <span className="text-rose-500">*</span></label>
                  <input
                    type="text"
                    required
                    maxLength={20}
                    placeholder="(00) 00000-0000"
                    value={newPatient.celular}
                    onChange={(e) => setNewPatient((p) => ({ ...p, celular: formatPhone(e.target.value) }))}
                    className="clinical-input font-mono"
                  />
                </div>
                <div>
                  <label className="clinical-label">Data de Nascimento <span className="text-rose-500">*</span></label>
                  <input
                    type="date"
                    required
                    value={newPatient.data_nascimento}
                    onChange={(e) => setNewPatient((p) => ({ ...p, data_nascimento: e.target.value }))}
                    className="clinical-input font-mono"
                  />
                </div>
                <div className="sm:col-span-2">
                  <label className="clinical-label">E-mail (opcional)</label>
                  <input
                    type="email"
                    maxLength={150}
                    value={newPatient.email}
                    onChange={(e) => setNewPatient((p) => ({ ...p, email: e.target.value }))}
                    className="clinical-input"
                  />
                </div>
              </div>
            </div>
          )}

          {cpfResult && (
            <div>
              <label className="clinical-label">Observações do Agendamento (opcional)</label>
              <textarea
                rows={2}
                maxLength={500}
                placeholder="Ex.: Paciente com urgência para troca de lentes..."
                value={observacao}
                onChange={(e) => setObservacao(e.target.value)}
                className="w-full px-3.5 py-2 bg-white border border-slate-200 rounded-xl font-medium text-slate-900 outline-none focus:border-forest-700 text-xs"
              />
            </div>
          )}

          <div className="pt-3 border-t border-slate-100 flex justify-between">
            <button type="button" onClick={() => setStep(1)} className="btn-secondary">
              Voltar
            </button>
            <button
              type="button"
              disabled={!canProceedToReview}
              onClick={() => { setErrorMessage(''); setStep(3); }}
              className="btn-primary"
            >
              <span>Revisar Agendamento</span>
            </button>
          </div>
        </div>
      )}

      {/* STEP 3 — REVISAO */}
      {step === 3 && selectedSlot && (
        <div className="clinical-panel p-5 sm:p-6 space-y-4 max-w-2xl mx-auto">
          <h3 className="font-bold text-sm text-slate-900 pb-2 border-b border-slate-100">
            Revisar e Confirmar Agendamento
          </h3>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 p-4 rounded-xl bg-slate-50 border border-slate-200/80">
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Paciente</span>
              <span className="font-bold text-slate-900">
                {cpfResult?.mode === 'found' ? cpfResult.paciente?.nome : newPatient.nome}
              </span>
              <span className="block text-[11px] font-mono text-slate-500">{cpfInput}</span>
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Celular</span>
              <span className="font-semibold text-slate-800">
                {cpfResult?.mode === 'found'
                  ? formatPhone(cpfResult.paciente?.celular)
                  : newPatient.celular}
              </span>
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Profissional</span>
              <span className="font-bold text-slate-900">{selectedProfissional?.nome}</span>
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Procedimento</span>
              <span className="font-bold text-slate-900">{selectedProcedimento?.nome}</span>
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Data</span>
              <span className="font-mono font-bold text-slate-900">{formatDate(selectedDate)}</span>
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase text-slate-400 block">Horário</span>
              <span className="font-mono font-bold text-forest-900">{selectedSlot.hora_inicio} às {selectedSlot.hora_fim}</span>
            </div>
            {observacao.trim() && (
              <div className="sm:col-span-2">
                <span className="text-[10px] font-bold uppercase text-slate-400 block">Observações</span>
                <p className="text-slate-700">{observacao}</p>
              </div>
            )}
          </div>

          <div className="pt-3 border-t border-slate-100 flex justify-between">
            <button type="button" onClick={() => setStep(2)} disabled={submitting} className="btn-secondary">
              Voltar
            </button>
            <button
              type="button"
              onClick={handleConfirmAgendamento}
              disabled={submitting}
              className="btn-primary"
            >
              {submitting ? <Loader2 className="w-4 h-4 animate-spin" /> : <Check className="w-4 h-4" />}
              <span>{submitting ? 'Confirmando...' : 'Confirmar Agendamento'}</span>
            </button>
          </div>
        </div>
      )}

      {/* STEP 4 — SUCESSO */}
      {step === 4 && createdAppointment && (
        <div className="clinical-panel p-6 sm:p-8 text-center space-y-4 max-w-xl mx-auto">
          <div className="w-12 h-12 rounded-2xl bg-emerald-100 text-emerald-700 flex items-center justify-center mx-auto">
            <CheckCircle2 className="w-7 h-7" />
          </div>
          <div>
            <h3 className="text-base font-extrabold text-slate-900">Agendamento Confirmado!</h3>
            <p className="text-xs text-slate-600 mt-1">
              O paciente <strong>{createdAppointment.paciente?.nome}</strong> foi agendado para{' '}
              <strong className="font-mono">{formatDate(createdAppointment.data)} às {createdAppointment.hora_inicio}</strong> com{' '}
              <strong>{createdAppointment.profissional}</strong>.
            </p>
          </div>
          <div className="pt-2 flex justify-center">
            <button type="button" onClick={handleResetFlow} className="btn-primary">
              <span>Fazer Novo Agendamento</span>
            </button>
          </div>
        </div>
      )}

      <CameraCaptureModal
        isOpen={cameraOpen}
        onClose={() => setCameraOpen(false)}
        onCapture={(captured) => {
          if (captured?.dataUrl) {
            setNewPatient((prev) => ({ ...prev, foto: captured.dataUrl }));
          }
        }}
      />

      <PartnerAgendamentoQuickModal
        agendamentoId={quickAgendamentoId}
        refreshKey={quickRefreshKey}
        onClose={() => setQuickAgendamentoId(null)}
        onEdit={(agd) => setEditingAgendamento(agd)}
        onCancel={(agd) => setCancelingAgendamento(agd)}
        onOpenReceita={(agd) => setReceitaAgendamentoId(agd.id)}
      />

      <PartnerEditarAgendamentoModal
        agendamento={editingAgendamento}
        onClose={() => setEditingAgendamento(null)}
        onSaved={() => {
          setQuickRefreshKey((k) => k + 1);
          loadDatas();
          if (selectedDate) loadHorarios(selectedDate);
          onAgendamentoConcluido?.();
        }}
      />

      <PartnerCancelarAgendamentoModal
        agendamento={cancelingAgendamento}
        onClose={() => setCancelingAgendamento(null)}
        onCanceled={() => {
          setQuickAgendamentoId(null);
          loadDatas();
          if (selectedDate) loadHorarios(selectedDate);
          onAgendamentoConcluido?.();
        }}
      />

      <PartnerReceitaOculosModal
        agendamentoId={receitaAgendamentoId}
        onClose={() => setReceitaAgendamentoId(null)}
      />
    </div>
  );
}
