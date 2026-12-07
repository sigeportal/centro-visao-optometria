import { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  Ban,
  Calendar,
  Edit3,
  Eye,
  Glasses,
  Loader2,
  RefreshCw,
  Search,
  User,
} from 'lucide-react';
import { listarAgendamentosPortal } from '../../api/portalParceiro';
import { STATUS_LABELS, STATUS_OPTIONS, toIsoDate } from '../../domain/agenda';
import { formatDate, formatPhone } from '../../utils/formatters';
import PartnerAgendamentoQuickModal from './PartnerAgendamentoQuickModal';
import PartnerEditarAgendamentoModal from './PartnerEditarAgendamentoModal';
import PartnerCancelarAgendamentoModal from './PartnerCancelarAgendamentoModal';
import PartnerReceitaOculosModal from './PartnerReceitaOculosModal';

function getStatusBadgeClass(status) {
  switch (String(status || '').toLowerCase()) {
    case 'confirmada':
      return 'bg-emerald-100 text-emerald-900 border-emerald-200';
    case 'realizada':
    case 'atendida':
      return 'bg-teal-100 text-teal-900 border-teal-200';
    case 'em_atendimento':
      return 'bg-indigo-100 text-indigo-900 border-indigo-200';
    case 'fila_espera':
      return 'bg-amber-100 text-amber-900 border-amber-200';
    case 'cancelada':
      return 'bg-rose-100 text-rose-800 border-rose-200';
    case 'faltou':
      return 'bg-slate-200 text-slate-700 border-slate-300';
    default:
      return 'bg-sky-100 text-sky-900 border-sky-200';
  }
}

export default function PartnerAgendamentosTab({ onChanged }) {
  const [inicio, setInicio] = useState(() => {
    const d = new Date();
    d.setDate(d.getDate() - 7);
    return toIsoDate(d);
  });
  const [fim, setFim] = useState(() => {
    const d = new Date();
    d.setDate(d.getDate() + 30);
    return toIsoDate(d);
  });
  const [status, setStatus] = useState('todos');
  const [busca, setBusca] = useState('');
  const [buscaDebounced, setBuscaDebounced] = useState('');

  const [items, setItems] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const [quickId, setQuickId] = useState(null);
  const [quickRefreshKey, setQuickRefreshKey] = useState(0);
  const [editingAgd, setEditingAgd] = useState(null);
  const [cancelingAgd, setCancelingAgd] = useState(null);
  const [receitaAgdId, setReceitaAgdId] = useState(null);

  useEffect(() => {
    const t = setTimeout(() => setBuscaDebounced(busca.trim()), 300);
    return () => clearTimeout(t);
  }, [busca]);

  const loadAgendamentos = useCallback(async (signal) => {
    setLoading(true);
    setError('');
    try {
      const data = await listarAgendamentosPortal(
        {
          inicio: inicio || undefined,
          fim: fim || undefined,
          status: status !== 'todos' ? status : undefined,
          busca: buscaDebounced || undefined,
        },
        { signal },
      );
      setItems(data);
    } catch (err) {
      if (err?.code !== 'ERR_CANCELED') {
        setItems([]);
        setError(
          err?.response?.data?.error?.message
          || err?.message
          || 'Não foi possível carregar os agendamentos.',
        );
      }
    } finally {
      if (!signal?.aborted) setLoading(false);
    }
  }, [inicio, fim, status, buscaDebounced]);

  useEffect(() => {
    const controller = new AbortController();
    loadAgendamentos(controller.signal);
    return () => controller.abort();
  }, [loadAgendamentos]);

  const handleAfterMutation = () => {
    setQuickRefreshKey((k) => k + 1);
    loadAgendamentos();
    onChanged?.();
  };

  return (
    <div className="space-y-4">
      {/* Filtros */}
      <div className="clinical-panel p-4 space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="font-bold text-sm text-slate-900">Agendamentos da Ótica</h2>
            <p className="text-[11px] text-slate-500">
              Visualize e gerencie exclusivamente os agendamentos vinculados à sua parceria.
            </p>
          </div>
          <button
            type="button"
            onClick={() => loadAgendamentos()}
            disabled={loading}
            className="btn-secondary py-1.5 px-3"
          >
            <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
            <span>Atualizar</span>
          </button>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-12 gap-2.5">
          <div className="lg:col-span-4">
            <label className="clinical-label">Buscar paciente, CPF ou profissional</label>
            <div className="relative">
              <Search className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2" />
              <input
                type="text"
                value={busca}
                onChange={(e) => setBusca(e.target.value)}
                placeholder="Nome, CPF, procedimento..."
                className="clinical-input pl-8"
              />
            </div>
          </div>

          <div className="lg:col-span-3">
            <label className="clinical-label">Status</label>
            <select
              value={status}
              onChange={(e) => setStatus(e.target.value)}
              className="clinical-input font-semibold"
            >
              <option value="todos">Todos os status</option>
              {STATUS_OPTIONS.map((opt) => (
                <option key={opt.code} value={opt.code}>{opt.label}</option>
              ))}
            </select>
          </div>

          <div className="lg:col-span-2">
            <label className="clinical-label">De</label>
            <input
              type="date"
              value={inicio}
              onChange={(e) => setInicio(e.target.value)}
              className="clinical-input font-mono"
            />
          </div>

          <div className="lg:col-span-2">
            <label className="clinical-label">Até</label>
            <input
              type="date"
              value={fim}
              onChange={(e) => setFim(e.target.value)}
              className="clinical-input font-mono"
            />
          </div>

          <div className="lg:col-span-1 flex items-end">
            <button
              type="button"
              onClick={() => {
                setInicio('');
                setFim('');
                setStatus('todos');
                setBusca('');
              }}
              className="btn-secondary w-full justify-center"
              title="Limpar filtros"
            >
              Limpar
            </button>
          </div>
        </div>
      </div>

      {error && (
        <div className="p-3.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 font-semibold flex items-center gap-2">
          <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" />
          <span>{error}</span>
        </div>
      )}

      {/* Listagem */}
      <div className="clinical-panel overflow-hidden">
        {loading ? (
          <div className="py-16 flex justify-center items-center gap-2 text-slate-600 font-semibold">
            <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
            <span>Carregando agendamentos...</span>
          </div>
        ) : items.length === 0 ? (
          <div className="py-16 text-center text-slate-400 space-y-1.5">
            <Calendar className="w-8 h-8 mx-auto opacity-40" />
            <p className="font-semibold text-slate-600">Nenhum agendamento encontrado para os filtros atuais.</p>
          </div>
        ) : (
          <>
            {/* Desktop Table */}
            <div className="hidden md:block overflow-x-auto">
              <table className="w-full text-left border-collapse">
                <thead>
                  <tr className="bg-slate-50 border-b border-slate-200 text-[10.5px] uppercase text-slate-500 font-bold">
                    <th className="py-3 px-4">Data / Horário</th>
                    <th className="py-3 px-4">Paciente</th>
                    <th className="py-3 px-4">Profissional / Procedimento</th>
                    <th className="py-3 px-4">Status</th>
                    <th className="py-3 px-4 text-right">Ações</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100">
                  {items.map((item) => (
                    <tr key={item.id} className="hover:bg-slate-50/70 transition-colors">
                      <td className="py-3 px-4 whitespace-nowrap">
                        <span className="font-mono font-bold text-slate-900 block">{formatDate(item.data)}</span>
                        <span className="font-mono text-[11px] text-forest-800 font-semibold">
                          {item.hora_inicio}–{item.hora_fim}
                        </span>
                      </td>
                      <td className="py-3 px-4">
                        <span className="font-bold text-slate-900 block">{item.paciente?.nome}</span>
                        <span className="text-[11px] text-slate-500 font-mono">
                          {item.paciente?.cpf}
                          {item.paciente?.celular ? ` • ${formatPhone(item.paciente.celular)}` : ''}
                        </span>
                      </td>
                      <td className="py-3 px-4">
                        <span className="font-semibold text-slate-800 block">{item.profissional}</span>
                        <span className="text-[11px] text-slate-500">{item.procedimento}</span>
                      </td>
                      <td className="py-3 px-4">
                        <span className={`inline-flex px-2.5 py-0.5 rounded-full border text-[10px] font-bold uppercase ${getStatusBadgeClass(item.status)}`}>
                          {STATUS_LABELS[item.status] || (item.status === 'atendida' ? 'Concluído' : item.status)}
                        </span>
                        {item.motivo_cancelamento && (
                          <span className="block text-[10.5px] text-rose-700 mt-1 max-w-xs truncate" title={item.motivo_cancelamento}>
                            {item.motivo_cancelamento}
                          </span>
                        )}
                      </td>
                      <td className="py-3 px-4">
                        <div className="flex items-center justify-end gap-1.5">
                          <button
                            type="button"
                            onClick={() => setQuickId(item.id)}
                            className="px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 font-bold text-[11px] inline-flex items-center gap-1"
                          >
                            <Eye className="w-3.5 h-3.5" />
                            <span>Detalhes</span>
                          </button>

                          {item.tem_receita_oculos && (
                            <button
                              type="button"
                              onClick={() => setReceitaAgdId(item.id)}
                              className="px-2.5 py-1.5 rounded-lg bg-emerald-700 hover:bg-emerald-800 text-white font-bold text-[11px] inline-flex items-center gap-1"
                              title="Visualizar e imprimir receita de óculos"
                            >
                              <Glasses className="w-3.5 h-3.5" />
                              <span>Receita</span>
                            </button>
                          )}

                          {item.pode_editar_agora && (
                            <button
                              type="button"
                              onClick={() => setEditingAgd(item)}
                              className="px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white hover:bg-slate-50 text-slate-700 font-bold text-[11px] inline-flex items-center gap-1"
                              title="Editar horário / observação"
                            >
                              <Edit3 className="w-3.5 h-3.5" />
                              <span>Editar</span>
                            </button>
                          )}

                          {item.pode_cancelar_agora && (
                            <button
                              type="button"
                              onClick={() => setCancelingAgd(item)}
                              className="px-2.5 py-1.5 rounded-lg border border-rose-200 bg-rose-50 hover:bg-rose-100 text-rose-700 font-bold text-[11px] inline-flex items-center gap-1"
                              title="Cancelar agendamento"
                            >
                              <Ban className="w-3.5 h-3.5" />
                              <span>Cancelar</span>
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>

            {/* Mobile Cards */}
            <div className="md:hidden divide-y divide-slate-100">
              {items.map((item) => (
                <div key={item.id} className="p-4 space-y-2.5">
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <span className="font-mono font-bold text-slate-900">
                        {formatDate(item.data)} • {item.hora_inicio}–{item.hora_fim}
                      </span>
                      <h4 className="font-bold text-sm text-slate-900 flex items-center gap-1.5 mt-0.5">
                        <User className="w-3.5 h-3.5 text-forest-700" />
                        {item.paciente?.nome}
                      </h4>
                      <span className="text-[11px] font-mono text-slate-500">{item.paciente?.cpf}</span>
                    </div>
                    <span className={`inline-flex px-2 py-0.5 rounded-full border text-[10px] font-bold uppercase ${getStatusBadgeClass(item.status)}`}>
                      {STATUS_LABELS[item.status] || (item.status === 'atendida' ? 'Concluído' : item.status)}
                    </span>
                  </div>

                  <div className="text-[11px] text-slate-600">
                    <span className="font-semibold text-slate-800">{item.profissional}</span> • {item.procedimento}
                  </div>

                  {item.motivo_cancelamento && (
                    <div className="text-[11px] text-rose-700 bg-rose-50 border border-rose-100 rounded-lg px-2.5 py-1.5">
                      {item.motivo_cancelamento}
                    </div>
                  )}

                  <div className="flex flex-wrap gap-1.5 pt-1">
                    <button
                      type="button"
                      onClick={() => setQuickId(item.id)}
                      className="btn-secondary py-1 px-2.5 text-[11px]"
                    >
                      <Eye className="w-3.5 h-3.5" />
                      <span>Detalhes</span>
                    </button>
                    {item.tem_receita_oculos && (
                      <button
                        type="button"
                        onClick={() => setReceitaAgdId(item.id)}
                        className="px-2.5 py-1 rounded-lg bg-emerald-700 text-white font-bold text-[11px] inline-flex items-center gap-1"
                      >
                        <Glasses className="w-3.5 h-3.5" />
                        <span>Receita de Óculos</span>
                      </button>
                    )}
                    {item.pode_editar_agora && (
                      <button
                        type="button"
                        onClick={() => setEditingAgd(item)}
                        className="btn-secondary py-1 px-2.5 text-[11px]"
                      >
                        <Edit3 className="w-3.5 h-3.5" />
                        <span>Editar</span>
                      </button>
                    )}
                    {item.pode_cancelar_agora && (
                      <button
                        type="button"
                        onClick={() => setCancelingAgd(item)}
                        className="px-2.5 py-1 rounded-lg bg-rose-50 border border-rose-200 text-rose-700 font-bold text-[11px] inline-flex items-center gap-1"
                      >
                        <Ban className="w-3.5 h-3.5" />
                        <span>Cancelar</span>
                      </button>
                    )}
                  </div>
                </div>
              ))}
            </div>
          </>
        )}
      </div>

      <PartnerAgendamentoQuickModal
        agendamentoId={quickId}
        refreshKey={quickRefreshKey}
        onClose={() => setQuickId(null)}
        onEdit={(agd) => setEditingAgd(agd)}
        onCancel={(agd) => setCancelingAgd(agd)}
        onOpenReceita={(agd) => setReceitaAgdId(agd.id)}
      />

      <PartnerEditarAgendamentoModal
        agendamento={editingAgd}
        onClose={() => setEditingAgd(null)}
        onSaved={handleAfterMutation}
      />

      <PartnerCancelarAgendamentoModal
        agendamento={cancelingAgd}
        onClose={() => setCancelingAgd(null)}
        onCanceled={() => {
          setQuickId(null);
          handleAfterMutation();
        }}
      />

      <PartnerReceitaOculosModal
        agendamentoId={receitaAgdId}
        onClose={() => setReceitaAgdId(null)}
      />
    </div>
  );
}
