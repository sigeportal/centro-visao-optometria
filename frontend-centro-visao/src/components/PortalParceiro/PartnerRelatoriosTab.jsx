import { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  BarChart3,
  CheckCircle2,
  Clock,
  Loader2,
  Printer,
  RefreshCw,
  UserCheck,
  UserX,
  XCircle,
} from 'lucide-react';
import { usePartnerAuth } from '../../context/PartnerAuthContext';
import { obterRelatoriosPortal } from '../../api/portalParceiro';
import { STATUS_LABELS, STATUS_OPTIONS } from '../../domain/agenda';
import { formatDate } from '../../utils/formatters';

function escapeHtml(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
}

function firstDayOfMonthIso() {
  const now = new Date();
  return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-01`;
}

function lastDayOfMonthIso() {
  const now = new Date();
  const last = new Date(now.getFullYear(), now.getMonth() + 1, 0);
  return `${last.getFullYear()}-${String(last.getMonth() + 1).padStart(2, '0')}-${String(last.getDate()).padStart(2, '0')}`;
}

function printReportHtml(reportData, parceria) {
  const resumo = reportData?.resumo || {};
  const itens = Array.isArray(reportData?.itens) ? reportData.itens : [];
  const periodo = reportData?.periodo || {};

  const rowsHtml = itens.map((item) => `
    <tr>
      <td style="border: 1px solid #cbd5e1; padding: 6px; font-family: monospace;">${escapeHtml(formatDate(item.data))} ${escapeHtml(item.hora_inicio)}</td>
      <td style="border: 1px solid #cbd5e1; padding: 6px;">${escapeHtml(item.paciente?.nome)}</td>
      <td style="border: 1px solid #cbd5e1; padding: 6px; font-family: monospace;">${escapeHtml(item.paciente?.cpf || '—')}</td>
      <td style="border: 1px solid #cbd5e1; padding: 6px;">${escapeHtml(item.profissional)}</td>
      <td style="border: 1px solid #cbd5e1; padding: 6px;">${escapeHtml(item.procedimento)}</td>
      <td style="border: 1px solid #cbd5e1; padding: 6px; font-weight: bold;">${escapeHtml(STATUS_LABELS[item.status] || (item.status === 'atendida' ? 'Concluído' : item.status))}</td>
    </tr>
  `).join('');

  const html = `<!doctype html>
  <html lang="pt-BR">
  <head>
    <meta charset="utf-8">
    <title>Relatório Operacional — ${escapeHtml(parceria?.nome || 'Parceiro')}</title>
    <style>
      * { box-sizing: border-box; margin: 0; padding: 0; }
      body { font-family: Arial, Helvetica, sans-serif; color: #0f172a; padding: 24px; font-size: 11px; }
      @page { margin: 12mm; size: auto; }
      @media print { body { padding: 0; } }
    </style>
  </head>
  <body>
    <div style="border-bottom: 2px solid #065f46; padding-bottom: 10px; margin-bottom: 14px; display: flex; justify-content: space-between; align-items: flex-end;">
      <div>
        <div style="font-size: 10px; font-weight: bold; color: #065f46; text-transform: uppercase;">Centro Visão Optometria • Portal do Parceiro</div>
        <h1 style="font-size: 16px; margin-top: 2px;">Relatório Operacional de Atendimentos</h1>
        <div style="margin-top: 4px; color: #475569;">Parceiro: <strong>${escapeHtml(parceria?.nome || '')}</strong> (${escapeHtml(parceria?.cidade || '')}/${escapeHtml(parceria?.estado || '')})</div>
      </div>
      <div style="text-align: right; color: #475569;">
        <div>Período: <strong>${escapeHtml(formatDate(periodo.inicio))} a ${escapeHtml(formatDate(periodo.fim))}</strong></div>
        <div>Emitido em: ${new Date().toLocaleDateString('pt-BR')}</div>
      </div>
    </div>

    <div style="display: grid; grid-template-columns: repeat(5, 1fr); gap: 8px; margin-bottom: 16px;">
      <div style="border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px;">
        <div style="font-size: 9px; text-transform: uppercase; color: #64748b;">Total</div>
        <div style="font-size: 16px; font-weight: bold;">${Number(resumo.total || 0)}</div>
      </div>
      <div style="border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px;">
        <div style="font-size: 9px; text-transform: uppercase; color: #065f46;">Atendidos</div>
        <div style="font-size: 16px; font-weight: bold; color: #065f46;">${Number(resumo.atendidas || 0)}</div>
      </div>
      <div style="border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px;">
        <div style="font-size: 9px; text-transform: uppercase; color: #0369a1;">Agend. / Conf.</div>
        <div style="font-size: 16px; font-weight: bold; color: #0369a1;">${Number(resumo.agendadas || 0) + Number(resumo.confirmadas || 0)}</div>
      </div>
      <div style="border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px;">
        <div style="font-size: 9px; text-transform: uppercase; color: #64748b;">Faltaram</div>
        <div style="font-size: 16px; font-weight: bold;">${Number(resumo.faltou || 0)}</div>
      </div>
      <div style="border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px;">
        <div style="font-size: 9px; text-transform: uppercase; color: #be123c;">Cancelados</div>
        <div style="font-size: 16px; font-weight: bold; color: #be123c;">${Number(resumo.canceladas || 0)}</div>
      </div>
    </div>

    <table style="width: 100%; border-collapse: collapse; font-size: 10.5px;">
      <thead>
        <tr style="background: #f1f5f9; text-align: left; text-transform: uppercase; font-size: 9.5px;">
          <th style="border: 1px solid #cbd5e1; padding: 6px;">Data / Hora</th>
          <th style="border: 1px solid #cbd5e1; padding: 6px;">Paciente</th>
          <th style="border: 1px solid #cbd5e1; padding: 6px;">CPF</th>
          <th style="border: 1px solid #cbd5e1; padding: 6px;">Profissional</th>
          <th style="border: 1px solid #cbd5e1; padding: 6px;">Procedimento</th>
          <th style="border: 1px solid #cbd5e1; padding: 6px;">Status</th>
        </tr>
      </thead>
      <tbody>
        ${rowsHtml || '<tr><td colspan="6" style="border: 1px solid #cbd5e1; padding: 12px; text-align: center; color: #64748b;">Nenhum registro no período.</td></tr>'}
      </tbody>
    </table>
  </body>
  </html>`;

  const iframe = document.createElement('iframe');
  iframe.style.position = 'fixed';
  iframe.style.right = '0';
  iframe.style.bottom = '0';
  iframe.style.width = '0';
  iframe.style.height = '0';
  iframe.style.border = '0';
  document.body.appendChild(iframe);

  const doc = iframe.contentWindow.document;
  doc.open();
  doc.write(html);
  doc.close();
  iframe.contentWindow.focus();
  setTimeout(() => {
    iframe.contentWindow.print();
    setTimeout(() => {
      if (document.body.contains(iframe)) document.body.removeChild(iframe);
    }, 1500);
  }, 250);
}

export default function PartnerRelatoriosTab() {
  const { parceria } = usePartnerAuth();
  const [inicio, setInicio] = useState(firstDayOfMonthIso);
  const [fim, setFim] = useState(lastDayOfMonthIso);
  const [status, setStatus] = useState('todos');

  const [report, setReport] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  const loadRelatorio = useCallback(async (signal) => {
    setLoading(true);
    setError('');
    try {
      const res = await obterRelatoriosPortal(
        {
          inicio: inicio || undefined,
          fim: fim || undefined,
          status: status !== 'todos' ? status : undefined,
        },
        { signal },
      );
      setReport(res);
    } catch (err) {
      if (err?.code !== 'ERR_CANCELED') {
        setReport(null);
        setError(err?.response?.data?.error?.message || err?.message || 'Não foi possível gerar o relatório.');
      }
    } finally {
      if (!signal?.aborted) setLoading(false);
    }
  }, [inicio, fim, status]);

  useEffect(() => {
    const controller = new AbortController();
    loadRelatorio(controller.signal);
    return () => controller.abort();
  }, [loadRelatorio]);

  const resumo = report?.resumo || {};
  const itens = Array.isArray(report?.itens) ? report.itens : [];

  return (
    <div className="space-y-4">
      <div className="clinical-panel p-4 space-y-3">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h2 className="font-bold text-sm text-slate-900 flex items-center gap-1.5">
              <BarChart3 className="w-4 h-4 text-forest-700" />
              <span>Relatório Operacional de Atendimentos</span>
            </h2>
            <p className="text-[11px] text-slate-500">
              Acompanhe quantitativos e status de comparecimento dos pacientes encaminhados pela sua ótica.
            </p>
          </div>
          <div className="flex items-center gap-2">
            <button
              type="button"
              onClick={() => loadRelatorio()}
              disabled={loading}
              className="btn-secondary py-1.5 px-3"
            >
              <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
              <span>Atualizar</span>
            </button>
            <button
              type="button"
              onClick={() => printReportHtml(report, parceria)}
              disabled={loading || !report}
              className="btn-primary py-1.5 px-3"
            >
              <Printer className="w-3.5 h-3.5" />
              <span>Imprimir Relatório</span>
            </button>
          </div>
        </div>

        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div>
            <label className="clinical-label">Data Inicial</label>
            <input
              type="date"
              value={inicio}
              onChange={(e) => setInicio(e.target.value)}
              className="clinical-input font-mono"
            />
          </div>
          <div>
            <label className="clinical-label">Data Final</label>
            <input
              type="date"
              value={fim}
              onChange={(e) => setFim(e.target.value)}
              className="clinical-input font-mono"
            />
          </div>
          <div>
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
        </div>
      </div>

      {error && (
        <div className="p-3.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-900 font-semibold flex items-center gap-2">
          <AlertCircle className="w-4 h-4 shrink-0 text-rose-600" />
          <span>{error}</span>
        </div>
      )}

      {/* Cards KPIs (somente quantidades operacionais) */}
      <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
        <div className="clinical-panel p-3.5">
          <span className="text-[10px] font-bold uppercase text-slate-400 block">Total</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-slate-900">{resumo.total || 0}</span>
            <BarChart3 className="w-4 h-4 text-slate-400" />
          </div>
        </div>
        <div className="clinical-panel p-3.5 border-emerald-200 bg-emerald-50/40">
          <span className="text-[10px] font-bold uppercase text-emerald-800 block">Atendidos</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-emerald-900">{resumo.atendidas || 0}</span>
            <CheckCircle2 className="w-4 h-4 text-emerald-600" />
          </div>
        </div>
        <div className="clinical-panel p-3.5">
          <span className="text-[10px] font-bold uppercase text-sky-700 block">Agend. / Conf.</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-sky-900">
              {Number(resumo.agendadas || 0) + Number(resumo.confirmadas || 0)}
            </span>
            <UserCheck className="w-4 h-4 text-sky-600" />
          </div>
        </div>
        <div className="clinical-panel p-3.5">
          <span className="text-[10px] font-bold uppercase text-amber-700 block">Fila / Atend.</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-amber-900">
              {Number(resumo.fila_espera || 0) + Number(resumo.em_atendimento || 0)}
            </span>
            <Clock className="w-4 h-4 text-amber-600" />
          </div>
        </div>
        <div className="clinical-panel p-3.5">
          <span className="text-[10px] font-bold uppercase text-slate-500 block">Faltaram</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-slate-700">{resumo.faltou || 0}</span>
            <UserX className="w-4 h-4 text-slate-500" />
          </div>
        </div>
        <div className="clinical-panel p-3.5 border-rose-200 bg-rose-50/40">
          <span className="text-[10px] font-bold uppercase text-rose-700 block">Cancelados</span>
          <div className="flex items-center justify-between mt-1">
            <span className="text-xl font-extrabold font-mono text-rose-800">{resumo.canceladas || 0}</span>
            <XCircle className="w-4 h-4 text-rose-600" />
          </div>
        </div>
      </div>

      {/* Lista detalhada */}
      <div className="clinical-panel overflow-hidden">
        {loading ? (
          <div className="py-14 flex justify-center items-center gap-2 text-slate-600 font-semibold">
            <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
            <span>Processando relatório...</span>
          </div>
        ) : itens.length === 0 ? (
          <div className="py-14 text-center text-slate-400">
            <p className="font-semibold text-slate-600">Nenhum atendimento registrado no período selecionado.</p>
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left border-collapse">
              <thead>
                <tr className="bg-slate-50 border-b border-slate-200 text-[10.5px] uppercase text-slate-500 font-bold">
                  <th className="py-3 px-4">Data / Horário</th>
                  <th className="py-3 px-4">Paciente</th>
                  <th className="py-3 px-4">Profissional</th>
                  <th className="py-3 px-4">Procedimento</th>
                  <th className="py-3 px-4">Status</th>
                  <th className="py-3 px-4">Observação / Motivo</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {itens.map((item) => (
                  <tr key={item.id} className="hover:bg-slate-50/70">
                    <td className="py-2.5 px-4 font-mono whitespace-nowrap">
                      <span className="font-bold text-slate-900">{formatDate(item.data)}</span>{' '}
                      <span className="text-slate-500">{item.hora_inicio}</span>
                    </td>
                    <td className="py-2.5 px-4">
                      <span className="font-bold text-slate-900 block">{item.paciente?.nome}</span>
                      <span className="font-mono text-[10.5px] text-slate-500">{item.paciente?.cpf}</span>
                    </td>
                    <td className="py-2.5 px-4 text-slate-700 font-medium">{item.profissional}</td>
                    <td className="py-2.5 px-4 text-slate-700">{item.procedimento}</td>
                    <td className="py-2.5 px-4 font-bold uppercase text-[10.5px] text-slate-800">
                      {STATUS_LABELS[item.status] || (item.status === 'atendida' ? 'Concluído' : item.status)}
                    </td>
                    <td className="py-2.5 px-4 text-[11px] text-slate-500 max-w-xs truncate">
                      {item.motivo_cancelamento || item.observacao || '—'}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
}
