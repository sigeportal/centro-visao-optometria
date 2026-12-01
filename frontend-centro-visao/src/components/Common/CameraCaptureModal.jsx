import { useCallback, useEffect, useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertTriangle, Camera, Check, Loader2, RefreshCw, RotateCcw, X } from 'lucide-react';
import { compressImage, formatFileSize } from '../../utils/imageCompressor';

export function mapCameraError(err) {
  const name = err?.name || '';

  if (name === 'NotAllowedError' || name === 'PermissionDeniedError') {
    return 'Permissão de câmera negada pelo navegador. Autorize o acesso nas configurações do site e tente novamente.';
  }
  if (name === 'NotFoundError' || name === 'DevicesNotFoundError') {
    return 'Nenhuma câmera encontrada ou a câmera foi desconectada.';
  }
  if (name === 'NotReadableError' || name === 'TrackStartError') {
    return 'A câmera está em uso por outro aplicativo. Feche o outro programa e tente novamente.';
  }
  if (name === 'OverconstrainedError') {
    return 'A câmera selecionada não está disponível. Tente selecionar outra câmera.';
  }
  if (name === 'SecurityError' || (typeof window !== 'undefined' && window.isSecureContext === false)) {
    return 'Não foi possível acessar a câmera neste navegador. Verifique as permissões ou envie uma foto do aparelho.';
  }

  return err?.message || (
    !globalThis.navigator?.mediaDevices?.getUserMedia
      ? 'Não foi possível acessar a câmera neste navegador. Verifique as permissões ou envie uma foto do aparelho.'
      : 'Não foi possível iniciar a câmera.'
  );
}

function isMobileOrTablet() {
  if (typeof window === 'undefined') return false;
  const coarse = window.matchMedia?.('(pointer: coarse)')?.matches;
  const ua = navigator.userAgent || '';
  return Boolean(coarse || /Android|iPhone|iPad|iPod/i.test(ua));
}

export function useCameraAvailability() {
  const [mode, setMode] = useState('none');

  useEffect(() => {
    let active = true;
    const mediaDevices = typeof navigator !== 'undefined' ? navigator.mediaDevices : null;

    const check = async () => {
      if (!mediaDevices?.getUserMedia) {
        if (active) setMode(isMobileOrTablet() ? 'file-capture' : 'none');
        return;
      }

      if (!mediaDevices.enumerateDevices) {
        if (active) setMode('stream');
        return;
      }

      try {
        const list = await mediaDevices.enumerateDevices();
        if (!active) return;
        const hasVideo = list.length === 0 || list.some((d) => d.kind === 'videoinput');
        setMode(hasVideo ? 'stream' : isMobileOrTablet() ? 'file-capture' : 'none');
      } catch {
        if (active) setMode('stream');
      }
    };

    check();
    mediaDevices?.addEventListener?.('devicechange', check);

    return () => {
      active = false;
      mediaDevices?.removeEventListener?.('devicechange', check);
    };
  }, []);

  return mode;
}

export default function CameraCaptureModal({ isOpen, onClose, onCapture }) {
  const titleId = useId();
  const videoRef = useRef(null);
  const streamRef = useRef(null);

  const [devices, setDevices] = useState([]);
  const [selectedDeviceId, setSelectedDeviceId] = useState('');
  const [loadingCamera, setLoadingCamera] = useState(false);
  const [capturing, setCapturing] = useState(false);
  const [captured, setCaptured] = useState(null);
  const [error, setError] = useState('');
  const [retrySeed, setRetrySeed] = useState(0);

  const stopStream = useCallback(() => {
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((track) => track.stop());
      streamRef.current = null;
    }
    if (videoRef.current) {
      videoRef.current.srcObject = null;
    }
  }, []);

  const handleClose = useCallback(() => {
    if (capturing) return;
    stopStream();
    setCaptured(null);
    setError('');
    onClose();
  }, [capturing, onClose, stopStream]);

  useEffect(() => {
    if (!isOpen) {
      stopStream();
      setCaptured(null);
      setError('');
      setLoadingCamera(false);
      return;
    }

    const onKeyDown = (event) => {
      if (event.key === 'Escape') {
        handleClose();
      }
    };

    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [handleClose, isOpen, stopStream]);

  useEffect(() => {
    if (!isOpen || captured) {
      stopStream();
      return;
    }

    let cancelled = false;

    const startCamera = async () => {
      stopStream();
      setLoadingCamera(true);
      setError('');

      if (!navigator.mediaDevices?.getUserMedia) {
        setError(mapCameraError({ name: 'SecurityError' }));
        setLoadingCamera(false);
        return;
      }

      try {
        const videoConstraints = selectedDeviceId
          ? { deviceId: { exact: selectedDeviceId }, width: { ideal: 1080 }, height: { ideal: 1080 } }
          : { facingMode: 'user', width: { ideal: 1080 }, height: { ideal: 1080 } };

        const stream = await navigator.mediaDevices.getUserMedia({
          video: videoConstraints,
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

        const activeDeviceId = stream.getVideoTracks()[0]?.getSettings?.()?.deviceId;
        if (activeDeviceId && !selectedDeviceId) {
          setSelectedDeviceId(activeDeviceId);
        }

        if (navigator.mediaDevices.enumerateDevices) {
          const allDevices = await navigator.mediaDevices.enumerateDevices();
          if (!cancelled) {
            setDevices(allDevices.filter((d) => d.kind === 'videoinput'));
          }
        }
      } catch (err) {
        if (!cancelled) {
          setError(mapCameraError(err));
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
  }, [captured, isOpen, retrySeed, selectedDeviceId, stopStream]);

  if (!isOpen) return null;

  const handleCapturePhoto = async () => {
    const video = videoRef.current;
    if (!video || !video.videoWidth || !video.videoHeight || capturing) return;

    setCapturing(true);
    setError('');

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
    } catch (err) {
      setError(err?.message || 'Falha ao capturar foto da câmera.');
    } finally {
      setCapturing(false);
    }
  };

  const handleRetake = () => {
    setCaptured(null);
    setError('');
  };

  const handleConfirm = () => {
    if (!captured) return;
    stopStream();
    onCapture(captured);
    setCaptured(null);
    onClose();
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
              <Camera className="w-4 h-4" />
            </div>
            <div>
              <h3 id={titleId} className="font-bold text-sm tracking-tight text-white">
                Capturar Foto pela Câmera
              </h3>
              <p className="text-[11px] text-forest-200/80">
                Centralize o rosto do paciente no enquadramento 1:1
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={handleClose}
            disabled={capturing}
            aria-label="Fechar captura de câmera"
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200/70 hover:text-white transition-colors"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Body */}
        <div className="p-5 space-y-4 text-xs">
          {!captured && devices.length > 1 && (
            <div>
              <label className="clinical-label">Selecionar Câmera</label>
              <select
                value={selectedDeviceId}
                onChange={(e) => setSelectedDeviceId(e.target.value)}
                disabled={loadingCamera || capturing}
                className="clinical-input font-medium"
              >
                {devices.map((device, index) => (
                  <option key={device.deviceId || index} value={device.deviceId}>
                    {device.label || `Câmera ${index + 1}`}
                  </option>
                ))}
              </select>
            </div>
          )}

          <div className="aspect-square w-full max-w-[340px] mx-auto rounded-2xl overflow-hidden bg-slate-950 relative border border-slate-200 shadow-inner flex items-center justify-center">
            {captured ? (
              <>
                <img
                  src={captured.dataUrl}
                  alt="Pré-visualização da foto capturada"
                  className="w-full h-full object-cover"
                />
                <span className="absolute bottom-2.5 right-2.5 text-[10.5px] font-bold text-emerald-800 bg-emerald-50/95 px-2.5 py-0.5 rounded-md border border-emerald-200 shadow-sm">
                  ✓ {formatFileSize(captured.sizeBytes)}
                </span>
              </>
            ) : error ? (
              <div className="p-5 text-center space-y-3 bg-slate-50 w-full h-full flex flex-col items-center justify-center">
                <div className="w-10 h-10 rounded-xl bg-rose-50 border border-rose-200 flex items-center justify-center text-rose-600">
                  <AlertTriangle className="w-5 h-5" />
                </div>
                <p className="text-xs text-slate-700 font-medium leading-relaxed">{error}</p>
                <button
                  type="button"
                  onClick={() => setRetrySeed((s) => s + 1)}
                  className="btn-secondary !py-1.5 !px-3 !text-xs flex items-center gap-1.5"
                >
                  <RefreshCw className="w-3.5 h-3.5" />
                  <span>Tentar novamente</span>
                </button>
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
                {/* Guia visual 1:1 */}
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
        </div>

        {/* Footer */}
        <div className="px-5 py-3.5 bg-slate-50 border-t border-slate-200/80 flex items-center justify-end gap-2">
          {captured ? (
            <>
              <button
                type="button"
                onClick={handleRetake}
                className="btn-secondary flex items-center gap-1.5"
              >
                <RotateCcw className="w-3.5 h-3.5" />
                <span>Tirar Novamente</span>
              </button>
              <button
                type="button"
                onClick={handleConfirm}
                className="btn-primary flex items-center gap-1.5"
              >
                <Check className="w-3.5 h-3.5" />
                <span>Usar Esta Foto</span>
              </button>
            </>
          ) : (
            <>
              <button
                type="button"
                onClick={handleClose}
                disabled={capturing}
                className="btn-secondary"
              >
                Cancelar
              </button>
              <button
                type="button"
                onClick={handleCapturePhoto}
                disabled={loadingCamera || Boolean(error) || capturing}
                className="btn-primary flex items-center gap-1.5"
              >
                {capturing ? (
                  <Loader2 className="w-3.5 h-3.5 animate-spin" />
                ) : (
                  <Camera className="w-3.5 h-3.5" />
                )}
                <span>{capturing ? 'Processando...' : 'Capturar Foto'}</span>
              </button>
            </>
          )}
        </div>
      </div>
    </div>
  );

  return createPortal(modalContent, document.body);
}
