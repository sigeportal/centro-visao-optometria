import api from './axios';

export async function obterDadosClinica(options = {}) {
  const response = await api.get('/v1/configuracoes/clinica', { signal: options.signal });
  return response.data?.data || {};
}

export async function atualizarDadosClinica(payload) {
  const response = await api.put('/v1/configuracoes/clinica', payload);
  return response.data?.data || {};
}

function arrayData(response) {
  return Array.isArray(response.data?.data) ? response.data.data : [];
}

export async function listarParcerias(params = {}, options = {}) {
  return arrayData(await api.get('/v1/configuracoes/parcerias', { params, signal: options.signal }));
}

export async function criarParceria(payload) {
  const response = await api.post('/v1/configuracoes/parcerias', payload);
  return response.data?.data || {};
}

export async function atualizarParceria(id, payload) {
  const response = await api.put(`/v1/configuracoes/parcerias/${id}`, payload);
  return response.data?.data || {};
}

export async function atualizarStatusParceria(id, ativo) {
  const response = await api.patch(`/v1/configuracoes/parcerias/${id}/ativo`, { ativo });
  return response.data?.data || {};
}

export async function obterPortalParceria(parceriaId, options = {}) {
  const response = await api.get(`/v1/configuracoes/parcerias/${parceriaId}/portal`, { signal: options.signal });
  return response.data?.data || {};
}

export async function salvarPortalParceria(parceriaId, payload) {
  const response = await api.put(`/v1/configuracoes/parcerias/${parceriaId}/portal`, payload);
  return response.data?.data || {};
}

export async function listarUsuariosParceria(parceriaId, options = {}) {
  return arrayData(await api.get(`/v1/configuracoes/parcerias/${parceriaId}/usuarios`, { signal: options.signal }));
}

export async function criarUsuarioParceria(parceriaId, payload) {
  const response = await api.post(`/v1/configuracoes/parcerias/${parceriaId}/usuarios`, payload);
  return response.data?.data || {};
}

export async function atualizarUsuarioParceria(parceriaId, usuarioId, payload) {
  const response = await api.put(`/v1/configuracoes/parcerias/${parceriaId}/usuarios/${usuarioId}`, payload);
  return response.data?.data || {};
}

export async function atualizarStatusUsuarioParceria(parceriaId, usuarioId, ativo) {
  const response = await api.patch(`/v1/configuracoes/parcerias/${parceriaId}/usuarios/${usuarioId}/ativo`, { ativo });
  return response.data?.data || {};
}

export async function redefinirSenhaUsuarioParceria(parceriaId, usuarioId, payload) {
  const response = await api.post(`/v1/configuracoes/parcerias/${parceriaId}/usuarios/${usuarioId}/redefinir-senha`, payload);
  return response.data?.data || {};
}

export async function listarProcedimentos(params = {}, options = {}) {
  return arrayData(await api.get('/v1/configuracoes/procedimentos', { params, signal: options.signal }));
}

export async function criarProcedimento(payload) {
  const response = await api.post('/v1/configuracoes/procedimentos', payload);
  return response.data?.data || {};
}

export async function atualizarProcedimento(id, payload) {
  const response = await api.put(`/v1/configuracoes/procedimentos/${id}`, payload);
  return response.data?.data || {};
}

export async function atualizarStatusProcedimento(id, ativo) {
  const response = await api.patch(`/v1/configuracoes/procedimentos/${id}/ativo`, { ativo });
  return response.data?.data || {};
}

export async function listarOrigensPaciente(params = {}, options = {}) {
  return arrayData(await api.get('/v1/configuracoes/origens-paciente', { params, signal: options.signal }));
}

export async function criarOrigemPaciente(payload) {
  const response = await api.post('/v1/configuracoes/origens-paciente', payload);
  return response.data?.data || {};
}

export async function atualizarOrigemPaciente(id, payload) {
  const response = await api.put(`/v1/configuracoes/origens-paciente/${id}`, payload);
  return response.data?.data || {};
}

export async function atualizarStatusOrigemPaciente(id, ativo) {
  const response = await api.patch(`/v1/configuracoes/origens-paciente/${id}/ativo`, { ativo });
  return response.data?.data || {};
}
