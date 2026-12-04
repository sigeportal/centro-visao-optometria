import portalApi from './portalAxios';

export function resolvePortalAssetUrl(path) {
  if (!path) return '';
  if (/^(https?:|data:|blob:)/i.test(path)) return path;
  const base = portalApi.defaults.baseURL || '';
  if (!base) return path;
  return `${base.replace(/\/$/, '')}${path.startsWith('/') ? '' : '/'}${path}`;
}

export async function loginPortalParceiro(login, senha) {
  const response = await portalApi.post('/v1/portal-parceiro/auth/login', { login, senha });
  return response.data;
}

export async function obterSessaoPortalParceiro(options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/auth/me', { signal: options.signal });
  return response.data?.data || {};
}

export async function listarNotificacoesPortal(options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/notificacoes', { signal: options.signal });
  return response.data?.data || { total_pendentes: 0, pendentes: [], historico: [] };
}

export async function marcarNotificacaoCiente(id) {
  const response = await portalApi.post(`/v1/portal-parceiro/notificacoes/${id}/ciente`);
  return response.data?.data || {};
}

export async function marcarTodasNotificacoesCiente() {
  const response = await portalApi.post('/v1/portal-parceiro/notificacoes/ciente-todas');
  return response.data?.data || {};
}

export async function listarDatasDisponiveisPortal(params = {}, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/agenda/datas-disponiveis', {
    params,
    signal: options.signal,
  });
  return Array.isArray(response.data?.data) ? response.data.data : [];
}

export async function listarHorariosPortal(params = {}, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/agenda/horarios', {
    params,
    signal: options.signal,
  });
  return response.data?.data || { blocos: [], slots: [] };
}

export async function buscarPacienteCpfPortal(cpf, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/pacientes/buscar-cpf', {
    params: { cpf },
    signal: options.signal,
  });
  return response.data?.data || { encontrado: false };
}

export async function cadastrarPacientePortal(payload) {
  const response = await portalApi.post('/v1/portal-parceiro/pacientes', payload);
  return response.data?.data || {};
}

export async function criarAgendamentoPortal(payload) {
  const response = await portalApi.post('/v1/portal-parceiro/agendamentos', payload);
  return response.data?.data || {};
}

export async function obterAgendamentoPortal(id, options = {}) {
  const response = await portalApi.get(`/v1/portal-parceiro/agendamentos/${id}`, { signal: options.signal });
  return response.data?.data || {};
}

export async function listarAgendamentosPortal(params = {}, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/agendamentos', {
    params,
    signal: options.signal,
  });
  return Array.isArray(response.data?.data) ? response.data.data : [];
}

export async function atualizarAgendamentoPortal(id, payload) {
  const response = await portalApi.put(`/v1/portal-parceiro/agendamentos/${id}`, payload);
  return response.data?.data || {};
}

export async function cancelarAgendamentoPortal(id, motivo = '') {
  const response = await portalApi.post(`/v1/portal-parceiro/agendamentos/${id}/cancelar`, { motivo });
  return response.data?.data || {};
}

export async function obterReceitaOculosPortal(agendamentoId, options = {}) {
  const response = await portalApi.get(`/v1/portal-parceiro/agendamentos/${agendamentoId}/receita-oculos`, {
    signal: options.signal,
  });
  return response.data?.data || {};
}

export async function listarClientesPortal(params = {}, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/pacientes', {
    params,
    signal: options.signal,
  });
  return Array.isArray(response.data?.data) ? response.data.data : [];
}

export async function listarAgendamentosClientePortal(pacienteId, options = {}) {
  const response = await portalApi.get(`/v1/portal-parceiro/pacientes/${pacienteId}/agendamentos`, {
    signal: options.signal,
  });
  return Array.isArray(response.data?.data) ? response.data.data : [];
}

export async function obterRelatoriosPortal(params = {}, options = {}) {
  const response = await portalApi.get('/v1/portal-parceiro/relatorios', {
    params,
    signal: options.signal,
  });
  return response.data?.data || {
    periodo: { inicio: '', fim: '' },
    resumo: {
      total: 0,
      agendadas: 0,
      confirmadas: 0,
      fila_espera: 0,
      em_atendimento: 0,
      atendidas: 0,
      faltou: 0,
      canceladas: 0,
    },
    itens: [],
  };
}
