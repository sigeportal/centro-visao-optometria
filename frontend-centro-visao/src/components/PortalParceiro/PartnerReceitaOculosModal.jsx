import { useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertCircle, Eye, Glasses, Loader2, Printer, X } from 'lucide-react';
import { obterReceitaOculosPortal } from '../../api/portalParceiro';
import { formatCEP, formatCNPJ, formatDate, formatPhone } from '../../utils/formatters';

function escapeHtml(value) {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
}

function hasNearValues(receita) {
  if (!receita) return false;
  const modo = String(receita.modo || '').toLowerCase();
  if (modo === 'longe_perto' || modo === 'ambos' || modo === 'perto') return true;
  if (String(receita.adicao || '').trim()) return true;
  const p = receita.perto || {};
  return ['od', 'oe'].some((eye) =>
    ['esferico', 'cilindrico', 'eixo', 'av', 'prisma', 'dnp'].some((k) => String(p?.[eye]?.[k] || '').trim() !== ''),
  );
}

function buildPrescriptionHtml(receita, data) {
  const clinic = data?.clinica || {};
  const paciente = data?.paciente || {};
  const consulta = data?.consulta || {};
  const cell = (value, fallback = '—') => escapeHtml(String(value || '').trim() || fallback);
  const observations = escapeHtml(receita?.observacoes || '').replaceAll('\n', '<br>');
  const showNear = hasNearValues(receita);
  const showFar = String(receita?.modo || '').toLowerCase() !== 'perto';

  const addressLine = [
    clinic?.endereco,
    clinic?.cidade && clinic?.estado ? `${clinic.cidade} - ${clinic.estado}` : (clinic?.cidade || clinic?.estado),
    clinic?.cep ? `CEP: ${formatCEP(clinic.cep)}` : null,
    clinic?.telefone ? `Tel/WhatsApp: ${formatPhone(clinic.telefone)}` : null,
  ].filter(Boolean).join(' • ');

  const grid = (title, obj) => `
    <div style="margin-top: 16px;">
      <div style="background: #f8fafc; border: 1px solid #cbd5e1; border-bottom: none; padding: 6px 12px; font-weight: bold; font-size: 11px; text-transform: uppercase; color: #1e293b;">
        ${escapeHtml(title)}
      </div>
      <table style="width: 100%; border-collapse: collapse; text-align: center; font-size: 11.5px;">
        <thead>
          <tr style="background: #f1f5f9; text-transform: uppercase; font-size: 10px; color: #475569;">
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px; width: 60px;">Olho</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">Esférico</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">Cilíndrico</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">Eixo</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">AV</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">Prisma</th>
            <th style="border: 1px solid #cbd5e1; padding: 8px 6px;">DNP</th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-weight: bold; color: #065f46; background: #f0fdf4;">OD</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace; font-weight: bold;">${cell(obj?.od?.esferico, 'Plano')}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.od?.cilindrico)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.od?.eixo ? `${String(obj.od.eixo).replace(/°/g, '')}°` : '')}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.od?.av)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.od?.prisma)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.od?.dnp)}</td>
          </tr>
          <tr>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-weight: bold; color: #065f46; background: #f0fdf4;">OE</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace; font-weight: bold;">${cell(obj?.oe?.esferico, 'Plano')}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.oe?.cilindrico)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.oe?.eixo ? `${String(obj.oe.eixo).replace(/°/g, '')}°` : '')}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.oe?.av)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.oe?.prisma)}</td>
            <td style="border: 1px solid #cbd5e1; padding: 8px 6px; font-family: monospace;">${cell(obj?.oe?.dnp)}</td>
          </tr>
        </tbody>
      </table>
    </div>
  `;

  return `<!doctype html>
  <html lang="pt-BR">
  <head>
    <meta charset="utf-8">
    <title>${escapeHtml(receita?.titulo || 'Prescrição para Óculos')}</title>
    <style>
      * { box-sizing: border-box; margin: 0; padding: 0; }
      body {
        font-family: Arial, Helvetica, sans-serif;
        color: #0f172a;
        background: #ffffff;
        padding: 24px;
        font-size: 12px;
        line-height: 1.4;
      }
      @page { margin: 12mm 15mm 15mm 15mm; size: auto; }
      @media print {
        body { padding: 0; background: #ffffff !important; }
      }
    </style>
  </head>
  <body>
    <div style="display: flex; align-items: center; justify-content: space-between; border-bottom: 2px solid #065f46; padding-bottom: 12px; margin-bottom: 16px;">
      <div style="display: flex; align-items: center; gap: 12px;">
        <img src="/logo-centro-visao.png" alt="Centro Visão" style="width: 48px; height: 48px; object-fit: contain;" />
        <div>
          <h1 style="font-size: 16px; font-weight: bold; text-transform: uppercase; color: #064e3b; letter-spacing: 0.5px;">
            ${escapeHtml(clinic?.nome || 'CENTRO VISÃO')}
          </h1>
          ${clinic?.cnpj ? `<div style="font-size: 10px; color: #334155; font-family: monospace; font-weight: bold; margin-top: 2px;">CNPJ: ${escapeHtml(formatCNPJ(clinic.cnpj))}</div>` : ''}
          ${addressLine ? `<div style="font-size: 9.5px; color: #64748b; font-family: monospace; margin-top: 2px;">${escapeHtml(addressLine)}</div>` : ''}
        </div>
      </div>
      <div style="text-align: right; font-size: 10px; color: #64748b;">
        <div style="font-weight: bold; color: #0f172a; text-transform: uppercase;">Receituário Óptico</div>
        <div>Emissão: ${new Date().toLocaleDateString('pt-BR')}</div>
      </div>
    </div>

    <div style="text-align: center; margin-bottom: 16px;">
      <h2 style="font-size: 14px; font-weight: bold; text-transform: uppercase; color: #0f172a; letter-spacing: 1px;">
        ${escapeHtml(receita?.titulo || 'Prescrição para Óculos')}
      </h2>
    </div>

    <div style="background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 10px 14px; margin-bottom: 16px; display: grid; grid-template-columns: 2fr 1fr 1fr; gap: 12px; font-size: 11px;">
      <div>
        <span style="font-size: 9.5px; font-weight: bold; text-transform: uppercase; color: #64748b; display: block;">Paciente</span>
        <strong style="font-size: 12px; color: #0f172a;">${escapeHtml(paciente?.nome || 'Paciente')}</strong>
      </div>
      <div>
        <span style="font-size: 9.5px; font-weight: bold; text-transform: uppercase; color: #64748b; display: block;">CPF</span>
        <span style="font-family: monospace; color: #334155;">${escapeHtml(paciente?.cpf || '—')}</span>
      </div>
      <div>
        <span style="font-size: 9.5px; font-weight: bold; text-transform: uppercase; color: #64748b; display: block;">Data da Consulta</span>
        <span style="font-family: monospace; color: #334155;">${escapeHtml(formatDate(consulta?.data || receita?.data) || new Date().toLocaleDateString('pt-BR'))}</span>
      </div>
    </div>

    ${showFar ? grid('Visão de Longe', receita) : ''}

    ${showNear ? `
      ${String(receita?.adicao || '').trim() ? `
        <div style="margin-top: 12px; padding: 8px 12px; background: #f8fafc; border: 1px solid #cbd5e1; border-radius: 6px; font-size: 11.5px;">
          <strong style="color: #065f46;">Adição:</strong> <span style="font-family: monospace; font-weight: bold;">${cell(receita.adicao)}</span>
        </div>
      ` : ''}
      ${grid('Visão de Perto', { od: receita?.perto?.od, oe: receita?.perto?.oe })}
    ` : ''}

    ${(receita?.lente || observations) ? `
      <div style="margin-top: 16px; border: 1px solid #e2e8f0; border-radius: 8px; padding: 10px 14px; background: #ffffff; font-size: 11px;">
        ${receita?.lente ? `<div style="margin-bottom: 6px;"><strong>Lente Recomendada:</strong> ${cell(receita.lente)}</div>` : ''}
        ${observations ? `<div><strong>Observações:</strong> <span style="color: #334155;">${observations}</span></div>` : ''}
      </div>
    ` : ''}

    <div style="margin-top: 48px; display: flex; align-items: flex-end; justify-content: space-between; font-size: 10px;">
      <div style="color: #64748b;">
        <div>Validade desta prescrição: 12 meses a contar da data de emissão.</div>
        <div style="margin-top: 2px;">Prescrição emitida via sistema eletrônico Centro Visão.</div>
      </div>
      <div style="text-align: center; width: 250px;">
        <div style="border-bottom: 1px solid #0f172a; margin-bottom: 6px;"></div>
        <div style="font-weight: bold; color: #0f172a; font-size: 11px;">${escapeHtml(consulta?.profissional || 'Optometrista Responsável')}</div>
        <div style="color: #64748b; font-size: 9.5px;">Optometrista Responsável</div>
      </div>
    </div>
  </body>
  </html>`;
}

function printViaIframe(html) {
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
      if (document.body.contains(iframe)) {
        document.body.removeChild(iframe);
      }
    }, 1500);
  }, 250);
}

function RefractionPreviewTable({ title, obj }) {
  const dash = (val, fallback = '—') => (String(val || '').trim() ? val : fallback);
  return (
    <div className="rounded-xl border border-slate-200 overflow-hidden">
      <div className="bg-slate-50 px-3 py-2 border-b border-slate-200 font-bold text-[11px] uppercase tracking-wider text-slate-700 flex items-center gap-1.5">
        <Eye className="w-3.5 h-3.5 text-forest-700" />
        <span>{title}</span>
      </div>
      <div className="overflow-x-auto">
        <table className="w-full text-center text-xs">
          <thead>
            <tr className="bg-slate-100/70 text-[10px] uppercase text-slate-500">
              <th className="py-2 px-2 border-b border-slate-200">Olho</th>
              <th className="py-2 px-2 border-b border-slate-200">Esférico</th>
              <th className="py-2 px-2 border-b border-slate-200">Cilíndrico</th>
              <th className="py-2 px-2 border-b border-slate-200">Eixo</th>
              <th className="py-2 px-2 border-b border-slate-200">AV</th>
              <th className="py-2 px-2 border-b border-slate-200">Prisma</th>
              <th className="py-2 px-2 border-b border-slate-200">DNP</th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            <tr>
              <td className="py-2 px-2 font-bold text-emerald-800 bg-emerald-50/70">OD</td>
              <td className="py-2 px-2 font-mono font-bold text-slate-900">{dash(obj?.od?.esferico, 'Plano')}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.od?.cilindrico)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{obj?.od?.eixo ? `${String(obj.od.eixo).replace(/°/g, '')}°` : '—'}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.od?.av)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.od?.prisma)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.od?.dnp)}</td>
            </tr>
            <tr>
              <td className="py-2 px-2 font-bold text-emerald-800 bg-emerald-50/70">OE</td>
              <td className="py-2 px-2 font-mono font-bold text-slate-900">{dash(obj?.oe?.esferico, 'Plano')}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.oe?.cilindrico)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{obj?.oe?.eixo ? `${String(obj.oe.eixo).replace(/°/g, '')}°` : '—'}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.oe?.av)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.oe?.prisma)}</td>
              <td className="py-2 px-2 font-mono text-slate-700">{dash(obj?.oe?.dnp)}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  );
}

export default function PartnerReceitaOculosModal({ agendamentoId, onClose }) {
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [data, setData] = useState(null);
  const [selectedIndex, setSelectedIndex] = useState(0);

  useEffect(() => {
    if (!agendamentoId) return undefined;
    const controller = new AbortController();
    setLoading(true);
    setError('');
    setSelectedIndex(0);
    obterReceitaOculosPortal(agendamentoId, { signal: controller.signal })
      .then((res) => setData(res))
      .catch((err) => {
        if (err?.code !== 'ERR_CANCELED') {
          setError(err?.response?.data?.error?.message || err?.message || 'Não foi possível carregar a receita de óculos.');
        }
      })
      .finally(() => {
        if (!controller.signal.aborted) setLoading(false);
      });
    return () => controller.abort();
  }, [agendamentoId]);

  const receitas = useMemo(() => (Array.isArray(data?.receitas) ? data.receitas : []), [data]);
  const currentReceita = receitas[selectedIndex] || null;

  if (!agendamentoId) return null;

  const handlePrint = () => {
    if (!currentReceita || !data) return;
    const html = buildPrescriptionHtml(currentReceita, data);
    printViaIframe(html);
  };

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-3xl shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 py-4 flex items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <div className="w-9 h-9 rounded-xl bg-white/10 border border-white/15 flex items-center justify-center">
              <Glasses className="w-5 h-5 text-amber-300" />
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-amber-300 block">
                Receituário Óptico • Somente Óculos
              </span>
              <h3 className="font-bold text-sm text-white">Prescrição para Óculos</h3>
            </div>
          </div>
          <button type="button" onClick={onClose} className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200 hover:text-white">
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-5 space-y-4 max-h-[75vh] overflow-y-auto">
          {loading ? (
            <div className="py-12 flex justify-center items-center gap-2 text-slate-600 font-semibold">
              <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
              <span>Carregando receita de óculos...</span>
            </div>
          ) : error ? (
            <div className="p-3.5 bg-rose-50 border border-rose-200 rounded-xl text-rose-800 font-semibold flex items-center gap-2">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{error}</span>
            </div>
          ) : currentReceita && (
            <>
              <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 p-3.5 rounded-xl bg-slate-50 border border-slate-200/80">
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Paciente</span>
                  <span className="font-bold text-slate-900">{data.paciente?.nome}</span>
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">CPF</span>
                  <span className="font-mono text-slate-700">{data.paciente?.cpf || '—'}</span>
                </div>
                <div>
                  <span className="text-[10px] font-bold uppercase text-slate-400 block">Consulta / Profissional</span>
                  <span className="font-semibold text-slate-800">
                    {formatDate(data.consulta?.data || currentReceita.data)} • {data.consulta?.profissional}
                  </span>
                </div>
              </div>

              {receitas.length > 1 && (
                <div className="flex flex-wrap gap-1.5 items-center">
                  <span className="text-[11px] font-bold text-slate-500 mr-1">Receitas desta consulta:</span>
                  {receitas.map((rec, idx) => (
                    <button
                      type="button"
                      key={rec.id || idx}
                      onClick={() => setSelectedIndex(idx)}
                      className={`px-3 py-1.5 rounded-lg border text-[11px] font-bold transition-colors ${
                        selectedIndex === idx
                          ? 'bg-forest-800 text-white border-forest-900'
                          : 'bg-white text-slate-700 border-slate-200 hover:bg-slate-50'
                      }`}
                    >
                      {rec.titulo || `Receita #${idx + 1}`}
                    </button>
                  ))}
                </div>
              )}

              {String(currentReceita.modo || '').toLowerCase() !== 'perto' && (
                <RefractionPreviewTable title="Visão de Longe" obj={currentReceita} />
              )}

              {hasNearValues(currentReceita) && (
                <div className="space-y-3">
                  {String(currentReceita.adicao || '').trim() && (
                    <div className="px-3.5 py-2 rounded-xl bg-emerald-50/70 border border-emerald-200 text-emerald-950 font-semibold">
                      Adição: <span className="font-mono font-bold">{currentReceita.adicao}</span>
                    </div>
                  )}
                  <RefractionPreviewTable
                    title="Visão de Perto"
                    obj={{ od: currentReceita.perto?.od, oe: currentReceita.perto?.oe }}
                  />
                </div>
              )}

              {(currentReceita.lente || currentReceita.observacoes) && (
                <div className="p-3.5 rounded-xl border border-slate-200 space-y-2 bg-white">
                  {currentReceita.lente && (
                    <div>
                      <span className="text-[10px] font-bold uppercase text-slate-400 block">Lente Recomendada</span>
                      <p className="font-semibold text-slate-800">{currentReceita.lente}</p>
                    </div>
                  )}
                  {currentReceita.observacoes && (
                    <div>
                      <span className="text-[10px] font-bold uppercase text-slate-400 block">Observações da Receita</span>
                      <p className="text-slate-700 whitespace-pre-line">{currentReceita.observacoes}</p>
                    </div>
                  )}
                </div>
              )}
            </>
          )}
        </div>

        <div className="p-4 bg-slate-50 border-t border-slate-200 flex items-center justify-between gap-2">
          <span className="text-[11px] text-slate-500">
            Visualização restrita à prescrição de óculos da parceria.
          </span>
          <div className="flex items-center gap-2">
            <button type="button" onClick={onClose} className="btn-secondary">
              Fechar
            </button>
            {!loading && !error && currentReceita && (
              <button type="button" onClick={handlePrint} className="btn-primary">
                <Printer className="w-4 h-4" />
                <span>Imprimir Receita de Óculos</span>
              </button>
            )}
          </div>
        </div>
      </div>
    </div>,
    document.body,
  );
}
