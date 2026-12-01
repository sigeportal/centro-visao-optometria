import { useCallback, useEffect, useRef, useState } from 'react';
import { useParams } from 'react-router-dom';
import {
  AlertTriangle,
  Camera,
  CheckCircle2,
  Clock,
  Loader2,
  RefreshCw,
  RotateCcw,
  Send,
  SwitchCamera,
} from 'lucide-react';
import { enviarFotoCapturaPublica, validarTokenCapturaFoto } from '../../api/capturaFoto';
import { compressImage, formatFileSize } from '../../utils/imageCompressor';
import { mapCameraError } from '../Common/CameraCaptureModal';
import { formatCountdown } from '../Common/QrCodeFotoModal';

const MOBILE_PAGE_TITLE = 'Captura de Foto | Centro Visão Optometria';

export default function CapturaFotoMobilePage() {
  const { token } = useParams();
  const videoRef = useRef(null);
  const streamRef = useRef(null);
  const fileInputRef = useRef(null);

  const canUseStream = Boolean(
    typeof navigator !== 'undefined' && navigator.mediaDevices?.getUserMedia
  );

  const [phase, setPhase] = useState('validating');
  const [remainingSeconds, setRemainingSeconds] = useState(0);
  const [invalidMessage, setInvalidMessage] = useState('');
  const [facingMode, setFacingMode] = useState('environment');
  const [loadingCamera, setLoadingCamera] = useState(false);
  const [cameraError, setCameraError] = useState('');
  const [cameraRetrySeed, setCameraRetrySeed] = useState(0);
  const [compressing, setCompressing] = useState(false);
  const [captured, setCaptured] = useState(null);
  const [sending, setSending] = useState(false);
  const [submitError, setSubmitError] = useState('');

  const stopStream = useCallback(() => {
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((track) => track.stop());
      streamRef.current = null;
    }
    if (videoRef.current) {
      videoRef.current.srcObject = null;
    }
  }, []);

  // Metadados de privacidade (título + no-referrer)
  useEffect(() => {
    const previousTitle = document.title;
    document.title = MOBILE_PAGE_TITLE;

    let meta = document.querySelector('meta[name="referrer"]');
    const hadMeta = Boolean(meta);
    const previousContent = meta?.getAttribute('content');

    if (!meta) {
      meta = document.createElement('meta');
      meta.setAttribute('name', 'referrer');
      document.head.appendChild(meta);
    }
    meta.setAttribute('content', 'no-referrer');

    return () => {
      document.title = previousTitle;
      if (hadMeta) {
        if (previousContent !== null && previousContent !== undefined) {
          meta.setAttribute('content', previousContent);
        } else {
          meta.removeAttribute('content');
        }
      } else {
        meta.remove();
      }
    };
  }, []);

  // Validação inicial do token público
  useEffect(() => {
    if (!token || !String(token).trim()) {
      setInvalidMessage('Link inválido ou incompleto. Gere um novo QR Code no computador.');
      setPhase('invalid');
      return undefined;
    }

    const controller = new AbortController();
    let active = true;

    setPhase('validating');
    setInvalidMessage('');

    validarTokenCapturaFoto(token, { signal: controller.signal })
      .then((data) => {
        if (!active) return;
        const secs = Number(data?.segundos_restantes || 0);
        if (!data?.valida || secs <= 0) {
          setInvalidMessage('Sessão expirada. Gere um novo QR Code no computador.');
          setPhase('invalid');
          return;
        }
        setRemainingSeconds(secs);
        setPhase('ready');
      })
      .catch((err) => {
        if (!active || err?.name === 'CanceledError' || err?.code === 'ERR_CANCELED') {
          return;
        }
        setInvalidMessage(
          err?.response?.data?.message ||
          err?.response?.data?.error?.message ||
          'Este QR Code não é mais válido ou já expirou. Gere um novo QR Code no computador.'
        );
        setPhase('invalid');
      });

    return () => {
      active = false;
      controller.abort();
    };
  }, [token]);

  // Contador regressivo enquanto a sessão está aberta
  useEffect(() => {
    if (!['ready', 'camera', 'preview'].includes(phase)) return undefined;

    const timer = window.setInterval(() => {
      setRemainingSeconds((prev) => {
        if (prev <= 1) {
          stopStream();
          setInvalidMessage('Sessão expirada. Gere um novo QR Code no computador.');
          setPhase('invalid');
          return 0;
        }
        return prev - 1;
      });
    }, 1000);

    return () => window.clearInterval(timer);
  }, [phase, stopStream]);

  // Controle da câmera em tempo real
  useEffect(() => {
    if (phase !== 'camera') {
      stopStream();
      return undefined;
    }

    let cancelled = false;

    const startCamera = async () => {
      stopStream();
      setLoadingCamera(true);
      setCameraError('');

      if (!navigator.mediaDevices?.getUserMedia) {
        setCameraError(mapCameraError({ name: 'SecurityError' }));
        setLoadingCamera(false);
        return;
      }

      try {
        const stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode, width: { ideal: 1080 }, height: { ideal: 1080 } },
          audio: false,
        });

        if (cancelled) {
          stream.getTracks().forEach((track) => track.stop());
          return;
        }

        streamRef.current = stream;
        if (videoRef.current) {
          videoRef.current.srcObject = stream;
          await videoRef.current.play().catch(() => {});
        }
      } catch (err) {
        if (!cancelled) {
          setCameraError(mapCameraError(err));
        }
      } finally {
        if (!cancelled) {
          setLoadingCamera(false);
        }
      }
    };

    startCamera();

    return () => {
      cancelled = true;
      stopStream();
    };
  }, [cameraRetrySeed, facingMode, phase, stopStream]);

  const handleFileChange = async (event) => {
    const file = event.target.files?.[0];
    if (!file) return;

    if (!file.type.startsWith('image/')) {
      setSubmitError('Selecione uma imagem válida (JPG, PNG ou WEBP).');
      if (fileInputRef.current) fileInputRef.current.value = '';
      return;
    }

    setCompressing(true);
    setSubmitError('');

    try {
      const compressed = await compressImage(file, {
        maxSize: 400,
        quality: 0.85,
        preferredMimeType: 'image/webp',
      });
      stopStream();
      setCaptured(compressed);
      setPhase('preview');
    } catch (err) {
      setSubmitError(err?.message || 'Falha ao processar a foto.');
    } finally {
      setCompressing(false);
      if (fileInputRef.current) fileInputRef.current.value = '';
    }
  };

  const handleCaptureStream = async () => {
    const video = videoRef.current;
    if (!video || !video.videoWidth || !video.videoHeight || compressing) return;

    setCompressing(true);
    setCameraError('');
    setSubmitError('');

    try {
      const canvas = document.createElement('canvas');
      canvas.width = video.videoWidth;
      canvas.height = video.videoHeight;

      const ctx = canvas.getContext('2d');
      if (!ctx) {
        throw new Error('Não foi possível inicializar a captura de imagem.');
      }

      ctx.drawImage(video, 0, 0, canvas.width, canvas.height);

      const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/jpeg', 0.92));
      const input = blob || canvas.toDataURL('image/jpeg', 0.92);

      const compressed = await compressImage(input, {
        maxSize: 400,
        quality: 0.85,
        preferredMimeType: 'image/webp',
      });

      stopStream();
      setCaptured(compressed);
      setPhase('preview');
    } catch (err) {
      setCameraError(err?.message || 'Falha ao capturar foto da câmera.');
    } finally {
      setCompressing(false);
    }
  };

  const handleRetake = () => {
    setCaptured(null);
    setSubmitError('');
    setCameraError('');
    setPhase(canUseStream ? 'camera' : 'ready');
  };

  const handleSendPhoto = async () => {
    if (!captured?.dataUrl || sending) return;

    setSending(true);
    setSubmitError('');

    try {
      await enviarFotoCapturaPublica(token, captured.dataUrl);
      stopStream();
      setPhase('sent');
    } catch (err) {
      const status = err?.response?.status;
      const msg =
        err?.response?.data?.message ||
        err?.response?.data?.error?.message ||
        err?.message ||
        'Não foi possível enviar a foto.';

      if (status === 404 || status === 410) {
        stopStream();
        setInvalidMessage(msg);
        setPhase('invalid');
      } else {
        setSubmitError(msg);
      }
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="min-h-screen bg-[#f8faf9] text-slate-800 flex flex-col">
      {/* Cabeçalho enxuto sem dados do paciente */}
      <header className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-4 py-4 shadow-sm">
        <div className="max-w-md mx-auto flex items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <div className="w-9 h-9 rounded-xl bg-forest-800 border border-forest-600 flex items-center justify-center text-amber-400 shrink-0">
              <Camera className="w-5 h-5" />
            </div>
            <div>
              <h1 className="text-sm font-bold leading-tight text-white">
                Centro Visão Optometria
              </h1>
              <p className="text-[11px] text-forest-200/85">
                Captura de foto para cadastro na clínica
              </p>
            </div>
          </div>

          {['ready', 'camera', 'preview'].includes(phase) && (
            <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-full bg-amber-400/15 border border-amber-300/35 text-amber-200 text-[11px] font-bold shrink-0">
              <Clock className="w-3.5 h-3.5" />
              <span>{formatCountdown(remainingSeconds)}</span>
            </span>
          )}
        </div>
      </header>

      <main className="flex-1 flex items-center justify-center p-4">
        <div className="w-full max-w-md bg-white rounded-2xl border border-slate-200/90 shadow-modal p-5 space-y-4">
          <input
            ref={fileInputRef}
            type="file"
            accept="image/*"
            capture="environment"
            className="hidden"
            onChange={handleFileChange}
          />

          {phase === 'validating' && (
            <div className="py-12 flex flex-col items-center justify-center text-center gap-3">
              <Loader2 className="w-8 h-8 animate-spin text-forest-700" />
              <p className="text-sm font-semibold text-slate-700">Validando sessão segura...</p>
            </div>
          )}

          {phase === 'invalid' && (
            <div className="py-8 flex flex-col items-center justify-center text-center gap-3">
              <div className="w-12 h-12 rounded-2xl bg-rose-50 border border-rose-200 flex items-center justify-center text-rose-600">
                <AlertTriangle className="w-6 h-6" />
              </div>
              <div className="space-y-1.5 max-w-xs">
                <h2 className="text-base font-bold text-slate-900">QR Code indisponível</h2>
                <p className="text-xs text-slate-600 leading-relaxed">{invalidMessage}</p>
              </div>
            </div>
          )}

          {phase === 'ready' && (
            <div className="space-y-4 text-center py-2">
              <div className="w-14 h-14 mx-auto rounded-2xl bg-forest-50 border border-forest-200 flex items-center justify-center text-forest-700">
                <Camera className="w-7 h-7" />
              </div>
              <div className="space-y-1">
                <h2 className="text-base font-bold text-slate-900">Pronto para fotografar</h2>
                <p className="text-xs text-slate-600 leading-relaxed">
                  Centralize o rosto em local iluminado. A foto será enviada diretamente para o cadastro aberto no computador.
                </p>
              </div>

              {submitError && (
                <div className="bg-rose-50 border border-rose-200 rounded-xl p-3 text-xs text-rose-900 font-semibold">
                  {submitError}
                </div>
              )}

              <div className="space-y-2.5 pt-1">
                {canUseStream ? (
                  <>
                    <button
                      type="button"
                      disabled={compressing}
                      onClick={() => setPhase('camera')}
                      className="btn-primary w-full justify-center !py-3.5 !text-sm"
                    >
                      <Camera className="w-4 h-4" />
                      <span>Abrir Câmera</span>
                    </button>
                    <button
                      type="button"
                      disabled={compressing}
                      onClick={() => fileInputRef.current?.click()}
                      className="btn-secondary w-full justify-center !py-2.5 !text-xs"
                    >
                      {compressing ? <Loader2 className="w-4 h-4 animate-spin" /> : null}
                      <span>Usar câmera nativa do aparelho</span>
                    </button>
                  </>
                ) : (
                  <button
                    type="button"
                    disabled={compressing}
                    onClick={() => fileInputRef.current?.click()}
                    className="btn-primary w-full justify-center !py-3.5 !text-sm"
                  >
                    {compressing ? (
                      <Loader2 className="w-4 h-4 animate-spin" />
                    ) : (
                      <Camera className="w-4 h-4" />
                    )}
                    <span>{compressing ? 'Processando foto...' : 'Tirar Foto com Câmera'}</span>
                  </button>
                )}
              </div>
            </div>
          )}

          {phase === 'camera' && (
            <div className="space-y-4">
              <div className="flex items-center justify-between gap-2">
                <span className="text-xs font-bold text-slate-700">
                  Enquadre o rosto na área 1:1
                </span>
                <button
                  type="button"
                  disabled={loadingCamera || compressing}
                  onClick={() => setFacingMode((prev) => (prev === 'environment' ? 'user' : 'environment'))}
                  className="btn-secondary !py-1.5 !px-2.5 !text-xs flex items-center gap-1.5"
                >
                  <SwitchCamera className="w-3.5 h-3.5 text-forest-700" />
                  <span>Alternar câmera</span>
                </button>
              </div>

              <div className="aspect-square w-full rounded-2xl overflow-hidden bg-slate-950 relative border border-slate-200 shadow-inner flex items-center justify-center">
                {cameraError ? (
                  <div className="p-5 text-center space-y-3 bg-slate-50 w-full h-full flex flex-col items-center justify-center">
                    <div className="w-10 h-10 rounded-xl bg-rose-50 border border-rose-200 flex items-center justify-center text-rose-600">
                      <AlertTriangle className="w-5 h-5" />
                    </div>
                    <p className="text-xs text-slate-700 font-medium leading-relaxed">{cameraError}</p>
                    <div className="flex flex-wrap items-center justify-center gap-2">
                      <button
                        type="button"
                        onClick={() => setCameraRetrySeed((s) => s + 1)}
                        className="btn-secondary !py-1.5 !px-3 !text-xs flex items-center gap-1.5"
                      >
                        <RefreshCw className="w-3.5 h-3.5" />
                        <span>Tentar novamente</span>
                      </button>
                      <button
                        type="button"
                        onClick={() => fileInputRef.current?.click()}
                        className="btn-primary !py-1.5 !px-3 !text-xs"
                      >
                        Usar câmera nativa
                      </button>
                    </div>
                  </div>
                ) : (
                  <>
                    <video
                      ref={videoRef}
                      autoPlay
                      playsInline
                      muted
                      className="w-full h-full object-cover"
                    />
                    <div className="pointer-events-none absolute inset-4 border-2 border-dashed border-white/55 rounded-2xl shadow-[0_0_0_9999px_rgba(2,43,34,0.18)]" />
                    {loadingCamera && (
                      <div className="absolute inset-0 bg-slate-950/75 flex flex-col items-center justify-center gap-2 text-white">
                        <Loader2 className="w-6 h-6 animate-spin text-amber-400" />
                        <span className="text-xs font-medium">Iniciando câmera...</span>
                      </div>
                    )}
                  </>
                )}
              </div>

              <button
                type="button"
                onClick={handleCaptureStream}
                disabled={loadingCamera || Boolean(cameraError) || compressing}
                className="btn-primary w-full justify-center !py-3.5 !text-sm"
              >
                {compressing ? (
                  <Loader2 className="w-4 h-4 animate-spin" />
                ) : (
                  <Camera className="w-4 h-4" />
                )}
                <span>{compressing ? 'Processando...' : 'Capturar Foto'}</span>
              </button>
            </div>
          )}

          {phase === 'preview' && captured && (
            <div className="space-y-4">
              <div className="aspect-square w-full rounded-2xl overflow-hidden bg-slate-100 relative border border-slate-200 shadow-inner">
                <img
                  src={captured.dataUrl}
                  alt="Pré-visualização da foto"
                  className="w-full h-full object-cover"
                />
                <span className="absolute bottom-2.5 right-2.5 text-[11px] font-bold text-emerald-800 bg-emerald-50/95 px-2.5 py-0.5 rounded-md border border-emerald-200 shadow-sm">
                  ✓ {formatFileSize(captured.sizeBytes)}
                </span>
              </div>

              {submitError && (
                <div className="bg-rose-50 border border-rose-200 rounded-xl p-3 text-xs text-rose-900 font-semibold">
                  {submitError}
                </div>
              )}

              <div className="space-y-2.5">
                <button
                  type="button"
                  disabled={sending}
                  onClick={handleSendPhoto}
                  className="btn-primary w-full justify-center !py-3.5 !text-sm"
                >
                  {sending ? (
                    <Loader2 className="w-4 h-4 animate-spin" />
                  ) : (
                    <Send className="w-4 h-4" />
                  )}
                  <span>
                    {sending ? 'Enviando...' : 'Confirmar e Enviar para o Computador'}
                  </span>
                </button>
                <button
                  type="button"
                  disabled={sending}
                  onClick={handleRetake}
                  className="btn-secondary w-full justify-center !py-2.5 !text-xs"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                  <span>Tirar Novamente</span>
                </button>
              </div>
            </div>
          )}

          {phase === 'sent' && (
            <div className="py-10 flex flex-col items-center justify-center text-center gap-3">
              <div className="w-14 h-14 rounded-2xl bg-emerald-50 border border-emerald-200 flex items-center justify-center text-emerald-600">
                <CheckCircle2 className="w-8 h-8" />
              </div>
              <div className="space-y-1.5 max-w-xs">
                <h2 className="text-base font-bold text-emerald-900">
                  Foto enviada com sucesso!
                </h2>
                <p className="text-xs text-slate-600 leading-relaxed">
                  Você já pode fechar esta aba. A foto aparecerá automaticamente no computador da recepção.
                </p>
              </div>
            </div>
          )}
        </div>
      </main>
    </div>
  );
}
