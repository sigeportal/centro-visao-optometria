import axios from 'axios';

const portalApi = axios.create({
  baseURL: import.meta.env.VITE_API_URL || (import.meta.env.DEV ? '' : 'http://localhost:9000'),
});

function isPortalLoginRequest(config) {
  return /\/v1\/portal-parceiro\/auth\/login\/?$/i.test(config?.url || '');
}

function shouldForcePartnerLogout(error) {
  if (error?.response?.status !== 401 || isPortalLoginRequest(error?.config)) {
    return false;
  }
  const currentToken = localStorage.getItem('co_partner_token');
  if (!currentToken) return false;
  const message =
    error?.response?.data?.error?.message ||
    error?.response?.data?.message ||
    '';
  return /token|jwt|expir|invalid|inválid|autentic|unauthor/i.test(String(message)) || !message;
}

portalApi.interceptors.request.use((config) => {
  const token = localStorage.getItem('co_partner_token');
  if (token) {
    config.headers = config.headers || {};
    config.headers.Authorization = `Bearer ${token}`;
  }
  return config;
});

portalApi.interceptors.response.use(
  (response) => response,
  (error) => {
    if (shouldForcePartnerLogout(error)) {
      localStorage.removeItem('co_partner_token');
      localStorage.removeItem('co_partner_user');
      window.dispatchEvent(new CustomEvent('co:partner:logout', {
        detail: { reason: 'unauthorized' },
      }));
    }
    return Promise.reject(error);
  },
);

export default portalApi;
