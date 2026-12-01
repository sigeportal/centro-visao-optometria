import axios from 'axios';
import api from './axios';

const publicApi = axios.create({
  baseURL: import.meta.env.VITE_API_URL || (import.meta.env.DEV ? '' : 'http://localhost:9000'),
});

export async function criarSessaoCapturaFoto() {
  const response = await api.post('/v1/capturas-foto');
  return response.data?.data;
}

export async function consultarSessaoCapturaFoto(id, options = {}) {
  const response = await api.get(`/v1/capturas-foto/${id}`, {
    signal: options.signal,
  });
  return response.data?.data;
}

export async function cancelarSessaoCapturaFoto(id) {
  const response = await api.delete(`/v1/capturas-foto/${id}`);
  return response.data;
}

export async function validarTokenCapturaFoto(token, options = {}) {
  const response = await publicApi.get(`/v1/captura-foto/${encodeURIComponent(token)}`, {
    signal: options.signal,
  });
  return response.data?.data;
}

export async function enviarFotoCapturaPublica(token, foto) {
  const response = await publicApi.post(`/v1/captura-foto/${encodeURIComponent(token)}`, {
    foto,
  });
  return response.data?.data;
}
