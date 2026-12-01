import { useCallback, useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { QRCodeSVG } from 'qrcode.react';
import { AlertTriangle, CheckCircle2, Clock, Loader2, RefreshCw, Smartphone, X } from 'lucide-react';
import {
  cancelarSessaoCapturaFoto,
  consultarSessaoCapturaFoto,
  criarSessaoCapturaFoto,
} from '../../api/capturaFoto';

const POLL_INTERVAL_MS = 1800;
const MAX_POLL_ERRORS = 3;

export function buildCaptureUrl(token, origin) {
  const cleanOrigin = String(origin || '').replace(/\/$/, '');
  return `${cleanOrigin}/captura-foto/${encodeURIComponent(token || '')}`;
}

export function formatCountdown(seconds) {
  const safe = Math.max(0, Math.floor(Number(seconds) || 0));
  const mins = Math.floor(safe / 60);
  const secs = safe % 60;
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

export function estimateDataUrlBytes(dataUrl) {
  if (!dataUrl || typeof dataUrl !== 'string') return 0;
  const commaIdx = dataUrl.indexOf(',');
  const rawBase64 = commaIdx >= 0 ? dataUrl.slice(commaIdx + 1) : dataUrl;
  if (!rawBase64) return 0;
  return Math.round((rawBase64.length * 3) / 4);
}

export default function QrCodeFotoModal({ isOpen, onClose, onCapture }) {
  const titleId = useId();
  const sessionIdRef = useRef(null);
  const consumedRef = useRef(false);
  const onCaptureRef = useRef(onCapture);
  const onCloseRef = useRef(onClose);

  const [phase, setPhase] = useState('loading');
  const [session, setSession] = useState(null);
  const [remainingSeconds, setRemainingSeconds] = useState(0);
  const [error, setError] = useState('');
  const [sessionSeed, setSessionSeed] = useState(0);

  useEffect(() => {
    onCaptureRef.current = onCapture;
    onCloseRef.current = onClose;
  }, [onCapture, onClose]);

  const cancelActiveSession = useCallback(() => {
    const activeId = sessionIdRef.current;
    if (activeId && !consumedRef.current) {
      sessionIdRef.current = null;
      cancelarSessaoCapturaFoto(activeId).catch(() => {});
    }
  }, []);

  const handleClose = useCallback(() => {
    cancelActiveSession();
    onCloseRef.current();
  }, [cancelActiveSession]);

  useEffect(() => {
    if (!isOpen) return undefined;

    const onKeyDown = (event) => {
      if (event.key === 'Escape') {
        handleClose();
      }
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [handleClose, isOpen]);

  // Criação e limpeza de sessão
  useEffect(() => {
    if (!isOpen) {
      cancelActiveSession();
      setPhase('loading');
      setSession(null);
      setRemainingSeconds(0);
      setError('');
      consumedRef.current = false;
      return undefined;
    }

    let cancelled = false;

    const initSession = async () => {
      cancelActiveSession();
      consumedRef.current = false;
      setPhase('loading');
      setSession(null);
      setRemainingSeconds(0);
      setError('');

      try {
        const created = await criarSessaoCapturaFoto();
        if (!created?.id || !created?.token) {
          throw new Error('Resposta inválida ao gerar sessão de captura.');
        }

        if (cancelled) {
          cancelarSessaoCapturaFoto(created.id).catch(() => {});
          return;
        }

        sessionIdRef.current = created.id;
        setSession(created);
        setRemainingSeconds(Number(created.ttl_segundos || 300));
        setPhase('aguardando');
      } catch (err) {
        if (!cancelled) {
          setError(
            err?.response?.data?.error?.message ||
            err?.response?.data?.message ||
            err?.message ||
            'Não foi possível gerar o QR Code de captura.'
          );
          setPhase('error');
        }
      }
    };

    initSession();

    return () => {
      cancelled = true;
      cancelActiveSession();
    };
  }, [cancelActiveSession, isOpen, sessionSeed]);

  // Contador regressivo de validade
  useEffect(() => {
    if (!isOpen || phase !== 'aguardando') return undefined;

    const timer = window.setInterval(() => {
      setRemainingSeconds((prev) => {
        if (prev <= 1) {
          sessionIdRef.current = null;
          setPhase('expirada');
          return 0;
        }
        return prev - 1;
      });
    }, 1000);

    return () => window.clearInterval(timer);
  }, [isOpen, phase]);

  // Polling sequencial
  useEffect(() => {
    if (!isOpen || phase !== 'aguardando' || !session?.id) return undefined;

    let cancelled = false;
    let pollTimeout = null;
    let activeController = null;
    let consecutiveErrors = 0;

    const pollOnce = async () => {
      if (cancelled) return;

      activeController = new AbortController();
      try {
        const data = await consultarSessaoCapturaFoto(session.id, {
          signal: activeController.signal,
        });

        if (cancelled) return;
        consecutiveErrors = 0;

        if (data?.status === 'recebida' && data?.foto) {
          consumedRef.current = true;
          sessionIdRef.current = null;
          setPhase('recebida');

          onCaptureRef.current({
            dataUrl: data.foto,
            base64: data.foto,
            mimeType: data.mime_type || 'image/webp',
            sizeBytes: estimateDataUrlBytes(data.foto),
          });
          return;
        }

        if (
          data?.status === 'expirada' ||
          data?.status === 'cancelada' ||
          data?.status === 'consumida'
        ) {
          sessionIdRef.current = null;
          setPhase('expirada');
          return;
        }

        pollTimeout = window.setTimeout(pollOnce, POLL_INTERVAL_MS);
      } catch (err) {
        if (cancelled || err?.name === 'CanceledError' || err?.code === 'ERR_CANCELED') {
          return;
        }

        const status = err?.response?.status;
        if (status === 404 || status === 410) {
          sessionIdRef.current = null;
          setPhase('expirada');
          return;
        }

        consecutiveErrors += 1;
        if (consecutiveErrors >= MAX_POLL_ERRORS) {
          setError(
            err?.response?.data?.message ||
            err?.message ||
            'Falha ao consultar o recebimento da foto.'
          );
          setPhase('error');
          return;
        }

        pollTimeout = window.setTimeout(pollOnce, POLL_INTERVAL_MS);
      }
    };

    pollTimeout = window.setTimeout(pollOnce, POLL_INTERVAL_MS);

    return () => {
      cancelled = true;
      if (pollTimeout) window.clearTimeout(pollTimeout);
      if (activeController) activeController.abort();
    };
  }, [isOpen, phase, session?.id]);

  // Fecha automaticamente após exibir o feedback de sucesso
  useEffect(() => {
    if (!isOpen || phase !== 'recebida') return undefined;
    const timer = window.setTimeout(() => {
      onCloseRef.current();
    }, 700);
    return () => window.clearTimeout(timer);
  }, [isOpen, phase]);

  if (!isOpen) return null;

  const publicOrigin = import.meta.env.VITE_PUBLIC_APP_URL || window.location.origin;
  const captureUrl = session?.token ? buildCaptureUrl(session.token, publicOrigin) : '';

  const handleRegenerate = () => {
    setSessionSeed((s) => s + 1);
  };

  const modalContent = (
    <div
      className="fixed inset-0 z-[10000] bg-slate-900/70 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto"
      role="dialog"
      aria-modal="true"
      aria-labelledby={titleId}
    >
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-md shadow-modal flex flex-col overflow-hidden my-auto animate-fade-in">
        {/* Header */}
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white p-4 sm:p-5 flex items-center justify-between border-b border-forest-700/60">
          <div className="flex items-center space-x-3">
            <div className="w-8 h-8 rounded-lg bg-forest-800 border border-forest-600 flex items-center justify-center text-amber-400 shadow-hairline">
              <Smartphone className="w-4 h-4" />
            </div>
            <div>
              <h3 id={titleId} className="font-bold text-sm tracking-tight text-white">
                Capturar Foto pelo Celular
              </h3>
              <p className="text-[11px] text-forest-200/80">
                QR Code temporário e de uso único para envio seguro
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={handleClose}
            aria-label="Fechar captura por QR Code"
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200/70 hover:text-white transition-colors"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Body */}
        <div className="p-5 space-y-4 text-xs">
          {phase === 'loading' && (
            <div className="py-12 flex flex-col items-center justify-center gap-2.5 text-slate-600">
              <Loader2 className="w-7 h-7 animate-spin text-forest-700" />
              <span className="font-semibold">Gerando sessão segura...</span>
            </div>
          )}

          {phase === 'aguardando' && captureUrl && (
            <div className="flex flex-col items-center text-center space-y-3.5">
              <div className="p-3 bg-white rounded-2xl border-2 border-slate-200 shadow-sm">
                <QRCodeSVG value={captureUrl} size={216} level="M" includeMargin />
              </div>

              <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full bg-amber-50 border border-amber-200 text-amber-900 font-bold text-[11px]">
                <Clock className="w-3.5 h-3.5 text-amber-600" />
                <span>Expira em {formatCountdown(remainingSeconds)}</span>
              </span>

              <p className="text-slate-600 leading-relaxed max-w-xs">
                Aponte a câmera do celular para o QR Code. Assim que enviar, a foto aparecerá aqui automaticamente.
              </p>
            </div>
          )}

          {phase === 'recebida' && (
            <div className="py-10 flex flex-col items-center justify-center text-center gap-2.5">
              <div className="w-12 h-12 rounded-2xl bg-emerald-50 border border-emerald-200 flex items-center justify-center text-emerald-600">
                <CheckCircle2 className="w-7 h-7" />
              </div>
              <p className="text-sm font-bold text-emerald-900">Foto recebida com sucesso!</p>
              <p className="text-[11px] text-slate-500">Aplicando no cadastro do paciente...</p>
            </div>
          )}

          {(phase === 'expirada' || phase === 'error') && (
            <div className="py-8 flex flex-col items-center justify-center text-center gap-3">
              <div className="w-11 h-11 rounded-2xl bg-rose-50 border border-rose-200 flex items-center justify-center text-rose-600">
                <AlertTriangle className="w-6 h-6" />
              </div>
              <div className="space-y-1 max-w-xs">
                <p className="text-sm font-bold text-slate-900">
                  {phase === 'expirada' ? 'QR Code expirado' : 'Erro na captura remota'}
                </p>
                <p className="text-xs text-slate-600 leading-relaxed">
                  {phase === 'expirada'
                    ? 'O tempo limite da sessão terminou. Gere um novo QR Code para tentar novamente.'
                    : error}
                </p>
              </div>
            </div>
          )}
        </div>

        {/* Footer */}
        <div className="px-5 py-3.5 bg-slate-50 border-t border-slate-200/80 flex items-center justify-end gap-2">
          <button
            type="button"
            onClick={handleClose}
            className="btn-secondary"
          >
            {phase === 'recebida' ? 'Fechar' : 'Cancelar'}
          </button>
          {(phase === 'expirada' || phase === 'error') && (
            <button
              type="button"
              onClick={handleRegenerate}
              className="btn-primary flex items-center gap-1.5"
            >
              <RefreshCw className="w-3.5 h-3.5" />
              <span>Gerar novo QR Code</span>
            </button>
          )}
        </div>
      </div>
    </div>
  );

  return createPortal(modalContent, document.body);
}
