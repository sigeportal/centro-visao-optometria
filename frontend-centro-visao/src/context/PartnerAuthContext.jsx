import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import {
  listarNotificacoesPortal,
  loginPortalParceiro,
  marcarNotificacaoCiente,
  marcarTodasNotificacoesCiente,
  obterSessaoPortalParceiro,
} from '../api/portalParceiro';

const PartnerAuthContext = createContext(null);

function normalizeToken(value) {
  if (!value) return null;
  const token = String(value).trim();
  if (!token || token === 'undefined' || token === 'null') return null;
  return token;
}

function readStoredSession() {
  const raw = localStorage.getItem('co_partner_user');
  if (!raw) return null;
  try {
    return JSON.parse(raw);
  } catch {
    localStorage.removeItem('co_partner_user');
    return null;
  }
}

const EMPTY_NOTIFICACOES = { total_pendentes: 0, pendentes: [], historico: [] };

export function PartnerAuthProvider({ children }) {
  const [token, setToken] = useState(() => normalizeToken(localStorage.getItem('co_partner_token')));
  const [session, setSession] = useState(readStoredSession);
  const [sessionLoading, setSessionLoading] = useState(() => Boolean(token));
  const [notificacoes, setNotificacoes] = useState(EMPTY_NOTIFICACOES);

  const persistSession = useCallback((data) => {
    localStorage.setItem('co_partner_user', JSON.stringify(data));
    setSession(data);
  }, []);

  const logout = useCallback(() => {
    localStorage.removeItem('co_partner_token');
    localStorage.removeItem('co_partner_user');
    setToken(null);
    setSession(null);
    setNotificacoes(EMPTY_NOTIFICACOES);
    setSessionLoading(false);
  }, []);

  const refreshNotificacoes = useCallback(async () => {
    if (!normalizeToken(localStorage.getItem('co_partner_token'))) return EMPTY_NOTIFICACOES;
    const data = await listarNotificacoesPortal();
    setNotificacoes({
      total_pendentes: Number(data.total_pendentes || 0),
      pendentes: Array.isArray(data.pendentes) ? data.pendentes : [],
      historico: Array.isArray(data.historico) ? data.historico : [],
    });
    return data;
  }, []);

  const refreshSession = useCallback(async () => {
    const data = await obterSessaoPortalParceiro();
    persistSession(data);
    await refreshNotificacoes();
    return data;
  }, [persistSession, refreshNotificacoes]);

  const login = useCallback(async (loginInput, senha) => {
    const result = await loginPortalParceiro(loginInput, senha);
    const payload = result?.data || {};
    const newToken = normalizeToken(payload.token);
    if (!result?.success || !newToken) {
      return {
        success: false,
        error: result?.error || { message: 'Resposta de login inválida.' },
      };
    }

    localStorage.setItem('co_partner_token', newToken);
    setToken(newToken);
    if (payload.sessao) {
      persistSession(payload.sessao);
    }
    try {
      await refreshSession();
      return result;
    } catch (error) {
      logout();
      throw error;
    }
  }, [logout, persistSession, refreshSession]);

  const confirmarCiencia = useCallback(async (notificacaoId) => {
    await marcarNotificacaoCiente(notificacaoId);
    await refreshNotificacoes();
  }, [refreshNotificacoes]);

  const confirmarCienciaTodas = useCallback(async () => {
    await marcarTodasNotificacoesCiente();
    await refreshNotificacoes();
  }, [refreshNotificacoes]);

  useEffect(() => {
    if (!token) {
      setSessionLoading(false);
      return undefined;
    }
    let active = true;
    setSessionLoading(true);
    Promise.all([obterSessaoPortalParceiro(), listarNotificacoesPortal()])
      .then(([sessaoData, notifData]) => {
        if (!active) return;
        persistSession(sessaoData);
        setNotificacoes({
          total_pendentes: Number(notifData.total_pendentes || 0),
          pendentes: Array.isArray(notifData.pendentes) ? notifData.pendentes : [],
          historico: Array.isArray(notifData.historico) ? notifData.historico : [],
        });
      })
      .catch(() => {
        if (active) logout();
      })
      .finally(() => {
        if (active) setSessionLoading(false);
      });

    return () => {
      active = false;
    };
  }, [token, logout, persistSession]);

  useEffect(() => {
    const handleForcedLogout = () => logout();
    window.addEventListener('co:partner:logout', handleForcedLogout);
    return () => window.removeEventListener('co:partner:logout', handleForcedLogout);
  }, [logout]);

  useEffect(() => {
    if (!token) return undefined;
    const handleFocus = () => {
      refreshNotificacoes().catch(() => {});
    };
    window.addEventListener('focus', handleFocus);
    return () => window.removeEventListener('focus', handleFocus);
  }, [token, refreshNotificacoes]);

  const value = useMemo(() => ({
    token,
    session,
    usuario: session?.usuario || null,
    parceria: session?.parceria || null,
    permissoes: session?.permissoes || {},
    profissionais: session?.profissionais || [],
    procedimentos: session?.procedimentos || [],
    notificacoes,
    sessionLoading,
    isAuthenticated: Boolean(normalizeToken(token)),
    login,
    logout,
    refreshSession,
    refreshNotificacoes,
    confirmarCiencia,
    confirmarCienciaTodas,
  }), [
    token,
    session,
    notificacoes,
    sessionLoading,
    login,
    logout,
    refreshSession,
    refreshNotificacoes,
    confirmarCiencia,
    confirmarCienciaTodas,
  ]);

  return <PartnerAuthContext.Provider value={value}>{children}</PartnerAuthContext.Provider>;
}

export function usePartnerAuth() {
  const ctx = useContext(PartnerAuthContext);
  if (!ctx) throw new Error('usePartnerAuth deve ser usado dentro de PartnerAuthProvider.');
  return ctx;
}
