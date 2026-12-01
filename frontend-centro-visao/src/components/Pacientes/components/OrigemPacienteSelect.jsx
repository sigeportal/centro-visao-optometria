import { useEffect, useMemo, useState } from 'react';
import { listarOrigensAtivasPaciente } from '../../../api/pacientes';

export const UNINFORMED_PATIENT_ORIGIN = 'Não sabe / Não lembra / Não quis informar';

export default function OrigemPacienteSelect({
  value = '',
  onChange,
  disabled = false,
  active = true,
  className = 'clinical-input font-medium',
}) {
  const [options, setOptions] = useState([]);

  useEffect(() => {
    if (!active) return undefined;
    const controller = new AbortController();
    listarOrigensAtivasPaciente({ signal: controller.signal })
      .then((data) => {
        if (!controller.signal.aborted) {
          setOptions(Array.isArray(data) ? data : []);
        }
      })
      .catch(() => {
        // Fallback mantem ao menos a opcao geral caso falhe o carregamento secundario
      });
    return () => controller.abort();
  }, [active]);

  const choices = useMemo(() => {
    const names = [];
    const seen = new Set();

    const addOption = (raw) => {
      const text = String(raw || '').trim();
      if (!text) return;
      const key = text.toLocaleLowerCase('pt-BR');
      if (seen.has(key)) return;
      seen.add(key);
      names.push(text);
    };

    options.forEach((item) => addOption(item?.nome));
    addOption(UNINFORMED_PATIENT_ORIGIN);
    if (value) addOption(value);

    return names;
  }, [options, value]);

  return (
    <select
      disabled={disabled}
      value={value || ''}
      onChange={(event) => onChange(event.target.value)}
      className={className}
    >
      <option value="">Selecione como conheceu a clínica...</option>
      {choices.map((option) => (
        <option key={option} value={option}>
          {option}
        </option>
      ))}
    </select>
  );
}
