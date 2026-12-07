import { useState, useRef } from 'react';
import { CalendarPlus, Camera, Check, Loader2, Smartphone, Trash2, Upload, User, X } from 'lucide-react';
import { criarPaciente, obterPaciente } from '../../api/pacientes';
import { adaptPatient, calculateAge, patientPayload } from '../../domain/pacientes';
import { maskCPF, maskPhone } from '../../utils/formatters';
import { compressImage, formatFileSize } from '../../utils/imageCompressor';
import CameraCaptureModal, { useCameraAvailability } from '../Common/CameraCaptureModal';
import QrCodeFotoModal from '../Common/QrCodeFotoModal';
import OrigemPacienteSelect from './components/OrigemPacienteSelect';

const INITIAL_FORM = {
  name: '', socialName: '', birthDate: '', gender: '', occupation: '', origin: '', phone: '', cpf: '',
  address: '', city: '', state: '', responsibleName: '', responsibleCpf: '', observations: '',
  photo: '',
};

function errorMessage(error) {
  return error?.response?.data?.error?.message || error?.message || 'Não foi possível cadastrar o paciente.';
}

function getInitials(name) {
  return String(name || '')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((part) => part.charAt(0))
    .join('')
    .toUpperCase();
}

export default function NovoPacienteModal({ isOpen, onClose, onSaveAndAttend }) {
  const cameraMode = useCameraAvailability();
  const [form, setForm] = useState(INITIAL_FORM);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [photoCompressing, setPhotoCompressing] = useState(false);
  const [photoSizeInfo, setPhotoSizeInfo] = useState('');
  const [cameraOpen, setCameraOpen] = useState(false);
  const [qrOpen, setQrOpen] = useState(false);
  const fileInputRef = useRef(null);
  const captureInputRef = useRef(null);

  if (!isOpen) return null;

  const isFormValid = form.name.trim().length > 0;
  const updateField = (field, value) => setForm((current) => ({ ...current, [field]: value }));

  const closeModal = () => {
    if (saving || photoCompressing) return;
    setCameraOpen(false);
    setQrOpen(false);
    setForm(INITIAL_FORM);
    setError('');
    setPhotoSizeInfo('');
    setPhotoCompressing(false);
    onClose();
  };

  const handlePhotoChange = async (event) => {
    const file = event.target.files?.[0];
    if (!file) return;

    if (!file.type.startsWith('image/')) {
      setError('Por favor, selecione um arquivo de imagem válido (JPG, PNG, WEBP).');
      return;
    }

    setPhotoCompressing(true);
    setError('');

    try {
      const compressed = await compressImage(file, {
        maxSize: 400,
        quality: 0.85,
        preferredMimeType: 'image/webp',
      });
      updateField('photo', compressed.dataUrl);
      setPhotoSizeInfo(`Foto otimizada: ${formatFileSize(compressed.sizeBytes)}`);
    } catch (err) {
      setError(err?.message || 'Falha ao comprimir imagem do paciente.');
    } finally {
      setPhotoCompressing(false);
      if (fileInputRef.current) fileInputRef.current.value = '';
      if (captureInputRef.current) captureInputRef.current.value = '';
    }
  };

  const handleCameraCapture = (compressed) => {
    updateField('photo', compressed.dataUrl);
    setPhotoSizeInfo(`Foto otimizada: ${formatFileSize(compressed.sizeBytes)}`);
    setError('');
  };

  const handleRemovePhoto = () => {
    updateField('photo', '');
    setPhotoSizeInfo('');
    if (fileInputRef.current) fileInputRef.current.value = '';
    if (captureInputRef.current) captureInputRef.current.value = '';
  };

  const handleSave = async (scheduleNow = false) => {
    if (!isFormValid || saving) return;
    setSaving(true);
    setError('');
    try {
      const created = await criarPaciente(patientPayload(form));
      const patient = adaptPatient(await obterPaciente(created.id));
      if (!patient) throw new Error('O paciente foi criado, mas não pôde ser carregado.');
      setForm(INITIAL_FORM);
      setPhotoSizeInfo('');
      onSaveAndAttend(patient, scheduleNow);
    } catch (requestError) {
      setError(errorMessage(requestError));
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="fixed inset-0 z-[9999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white rounded-2xl border border-slate-200/90 w-full max-w-2xl shadow-modal flex flex-col max-h-[90vh] my-auto animate-fade-in overflow-hidden">
        {/* Header */}
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white p-4 sm:p-5 flex items-center justify-between border-b border-forest-700/60">
          <div className="flex items-center space-x-3">
            <div className="w-8 h-8 rounded-lg bg-forest-800 border border-forest-600 flex items-center justify-center text-amber-400 font-bold shadow-hairline">
              <User className="w-4 h-4" />
            </div>
            <div>
              <h3 className="font-bold text-sm tracking-tight text-white">Cadastrar Paciente</h3>
              <p className="text-[11px] text-forest-200/80">Novo cadastro com prontuário clínico integrado</p>
            </div>
          </div>
          <button
            type="button"
            onClick={closeModal}
            disabled={saving || photoCompressing}
            className="p-1.5 rounded-lg hover:bg-white/10 text-forest-200/70 hover:text-white transition-colors"
            title="Fechar"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-5 sm:p-6 space-y-4 overflow-y-auto flex-1 text-xs">
          {error && (
            <div className="bg-rose-50 border border-rose-200 rounded-xl p-3 text-xs text-rose-900 font-semibold shadow-hairline" role="alert">
              {error}
            </div>
          )}

          {/* Seção Avatar do Paciente */}
          <div className="flex flex-col sm:flex-row items-center sm:items-start gap-4 p-3.5 rounded-xl bg-slate-50 border border-slate-200/80">
            <div className="w-18 h-18 sm:w-20 sm:h-20 rounded-2xl overflow-hidden border-2 border-slate-200 bg-white shadow-xs flex items-center justify-center shrink-0">
              {form.photo ? (
                <img
                  src={form.photo}
                  alt={form.name || 'Paciente'}
                  className="w-full h-full object-cover"
                />
              ) : (
                <div className="w-full h-full flex flex-col items-center justify-center text-forest-800 bg-forest-50/70 font-bold">
                  {form.name ? (
                    <span className="text-base">{getInitials(form.name)}</span>
                  ) : (
                    <User className="w-7 h-7 text-forest-600/70" />
                  )}
                </div>
              )}
            </div>

            <div className="flex-1 space-y-1.5 text-center sm:text-left">
              <div>
                <span className="text-xs font-bold text-slate-800 block">Foto do Paciente</span>
                <p className="text-[11px] text-slate-500">
                  Adicione uma foto de identificação para o prontuário clínico (comprimida automaticamente para WebP leve).
                </p>
              </div>

              {photoCompressing && (
                <div className="flex items-center gap-1.5 text-forest-700 text-[11px] font-medium justify-center sm:justify-start">
                  <Loader2 className="w-3.5 h-3.5 animate-spin" />
                  <span>Comprimindo imagem...</span>
                </div>
              )}

              {photoSizeInfo && (
                <span className="inline-block text-[10.5px] font-bold text-emerald-800 bg-emerald-50 px-2 py-0.5 rounded-md border border-emerald-200">
                  ✓ {photoSizeInfo}
                </span>
              )}

              <div className="flex flex-wrap items-center gap-2 justify-center sm:justify-start pt-1">
                <input
                  ref={fileInputRef}
                  type="file"
                  accept="image/jpeg,image/png,image/webp,image/jpg"
                  className="hidden"
                  onChange={handlePhotoChange}
                />
                {cameraMode === 'file-capture' && (
                  <input
                    ref={captureInputRef}
                    type="file"
                    accept="image/*"
                    capture="user"
                    className="hidden"
                    onChange={handlePhotoChange}
                  />
                )}
                <button
                  type="button"
                  disabled={saving || photoCompressing}
                  onClick={() => fileInputRef.current?.click()}
                  className="btn-secondary !py-1.5 !px-2.5 !text-xs flex items-center gap-1.5 font-semibold"
                >
                  <Upload className="w-3.5 h-3.5 text-forest-700" />
                  <span>Enviar arquivo</span>
                </button>

                {cameraMode !== 'none' && (
                  <button
                    type="button"
                    disabled={saving || photoCompressing}
                    onClick={() => (
                      cameraMode === 'stream'
                        ? setCameraOpen(true)
                        : captureInputRef.current?.click()
                    )}
                    className="btn-secondary !py-1.5 !px-2.5 !text-xs flex items-center gap-1.5 font-semibold"
                  >
                    <Camera className="w-3.5 h-3.5 text-forest-700" />
                    <span>Usar câmera</span>
                  </button>
                )}

                <button
                  type="button"
                  disabled={saving || photoCompressing}
                  onClick={() => setQrOpen(true)}
                  className="btn-secondary !py-1.5 !px-2.5 !text-xs flex items-center gap-1.5 font-semibold"
                >
                  <Smartphone className="w-3.5 h-3.5 text-forest-700" />
                  <span>Capturar pelo celular</span>
                </button>

                {form.photo && (
                  <button
                    type="button"
                    disabled={saving || photoCompressing}
                    onClick={handleRemovePhoto}
                    className="btn-secondary !py-1.5 !px-2.5 !text-xs !text-rose-700 hover:!bg-rose-50 hover:!border-rose-300 flex items-center gap-1 font-semibold"
                  >
                    <Trash2 className="w-3.5 h-3.5 text-rose-600" />
                    <span>Remover</span>
                  </button>
                )}
              </div>
            </div>
          </div>

          <div>
            <label className="clinical-label">
              Nome Completo <span className="text-rose-600">*</span>
            </label>
            <input
              type="text"
              value={form.name}
              onChange={(event) => updateField('name', event.target.value)}
              className="clinical-input font-bold"
              placeholder="Ex.: Maria da Silva"
            />
          </div>
          <div>
            <label className="clinical-label">Nome Social</label>
            <input
              type="text"
              value={form.socialName}
              onChange={(event) => updateField('socialName', event.target.value)}
              className="clinical-input font-medium"
            />
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="clinical-label">CPF</label>
              <input
                type="text"
                maxLength={14}
                value={form.cpf}
                onChange={(event) => updateField('cpf', maskCPF(event.target.value))}
                placeholder="000.000.000-00"
                className="clinical-input font-mono font-bold"
              />
            </div>
            <div>
              <label className="clinical-label">Celular / WhatsApp</label>
              <input
                type="text"
                maxLength={15}
                value={form.phone}
                onChange={(event) => updateField('phone', maskPhone(event.target.value))}
                placeholder="(00) 00000-0000"
                className="clinical-input font-medium font-mono"
              />
            </div>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <div className="flex items-center justify-between mb-1.5">
                <label className="clinical-label !mb-0">Data de Nascimento</label>
                {form.birthDate && calculateAge(form.birthDate) !== null && (
                  <span className="text-[10.5px] font-bold text-forest-800 bg-forest-50 px-2 py-0.5 rounded-md border border-forest-200/80 leading-none">
                    {calculateAge(form.birthDate)} {calculateAge(form.birthDate) === 1 ? 'ano' : 'anos'}
                  </span>
                )}
              </div>
              <input
                type="date"
                value={form.birthDate}
                onChange={(event) => updateField('birthDate', event.target.value)}
                className="clinical-input font-medium"
              />
            </div>
            <div>
              <label className="clinical-label">Sexo / Gênero</label>
              <select
                value={form.gender}
                onChange={(event) => updateField('gender', event.target.value)}
                className="clinical-input font-medium"
              >
                <option value="">Não informado</option>
                <option value="Feminino">Feminino</option>
                <option value="Masculino">Masculino</option>
                <option value="Outro">Outro</option>
              </select>
            </div>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
            <div>
              <label className="clinical-label">Profissão / Ocupação</label>
              <input
                type="text"
                maxLength={100}
                value={form.occupation}
                onChange={(event) => updateField('occupation', event.target.value)}
                className="clinical-input font-medium"
                placeholder="Ex.: Professor(a), Estudante, Autônomo(a)"
              />
            </div>
            <div>
              <label className="clinical-label">Como conheceu a clínica?</label>
              <OrigemPacienteSelect
                value={form.origin}
                onChange={(value) => updateField('origin', value)}
                active={isOpen}
              />
            </div>
          </div>
          <div>
            <label className="clinical-label">Logradouro e Número</label>
            <input
              type="text"
              maxLength={255}
              value={form.address}
              onChange={(event) => updateField('address', event.target.value)}
              className="clinical-input font-medium"
              placeholder="Ex.: Rua das Flores, 123"
            />
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-[1fr_110px] gap-3">
            <div>
              <label className="clinical-label">Cidade</label>
              <input
                type="text"
                value={form.city}
                onChange={(event) => updateField('city', event.target.value)}
                className="clinical-input font-medium"
              />
            </div>
            <div>
              <label className="clinical-label">UF</label>
              <input
                type="text"
                maxLength={2}
                value={form.state}
                onChange={(event) => updateField('state', event.target.value.toUpperCase())}
                className="clinical-input font-bold uppercase"
              />
            </div>
          </div>
          <div className="pt-3.5 border-t border-slate-100">
            <span className="font-bold text-[10.5px] uppercase text-forest-800 tracking-wider block mb-3">
              Responsável Legal <span className="normal-case text-slate-400 font-medium tracking-normal">(opcional)</span>
            </span>
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div>
                <label className="clinical-label">Nome do responsável</label>
                <input
                  type="text"
                  maxLength={150}
                  value={form.responsibleName}
                  onChange={(event) => updateField('responsibleName', event.target.value)}
                  className="clinical-input font-medium"
                  placeholder="Nome completo"
                />
              </div>
              <div>
                <label className="clinical-label">CPF do responsável</label>
                <input
                  type="text"
                  maxLength={14}
                  value={form.responsibleCpf}
                  onChange={(event) => updateField('responsibleCpf', maskCPF(event.target.value))}
                  className="clinical-input font-mono font-bold"
                  placeholder="000.000.000-00"
                />
              </div>
            </div>
          </div>
          <div className="pt-3.5 border-t border-slate-100">
            <div className="flex items-center justify-between mb-1">
              <label className="clinical-label mb-0">Observações</label>
              <span className="text-[10px] font-mono text-slate-400">
                {(form.observations || '').length}/5000
              </span>
            </div>
            <textarea
              rows={3}
              maxLength={5000}
              value={form.observations}
              onChange={(event) => updateField('observations', event.target.value)}
              className="clinical-input p-2.5 font-medium"
              placeholder="Informações adicionais sobre o paciente (opcional)..."
            />
          </div>
        </div>

        <div className="p-4 bg-slate-50/80 border-t border-slate-200/80 flex flex-col-reverse sm:flex-row sm:items-center sm:justify-between gap-2 text-xs">
          <button
            type="button"
            onClick={closeModal}
            disabled={saving || photoCompressing}
            className="btn-secondary"
          >
            Cancelar
          </button>
          <div className="flex flex-col-reverse sm:flex-row gap-2">
            <button
              type="button"
              disabled={!isFormValid || saving || photoCompressing}
              onClick={() => handleSave(true)}
              className="btn-accent"
            >
              <CalendarPlus className="w-4 h-4" />
              <span>Salvar e Agendar</span>
            </button>
            <button
              type="button"
              disabled={!isFormValid || saving || photoCompressing}
              onClick={() => handleSave(false)}
              className="btn-primary"
            >
              {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Check className="w-4 h-4" />}
              <span>{saving ? 'Salvando...' : 'Salvar'}</span>
            </button>
          </div>
        </div>
      </div>
      {cameraMode === 'stream' && (
        <CameraCaptureModal
          isOpen={cameraOpen}
          onClose={() => setCameraOpen(false)}
          onCapture={handleCameraCapture}
        />
      )}
      <QrCodeFotoModal
        isOpen={qrOpen}
        onClose={() => setQrOpen(false)}
        onCapture={handleCameraCapture}
      />
    </div>
  );
}
