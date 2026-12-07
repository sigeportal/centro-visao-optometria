import { useState } from 'react';
import { AlertCircle, Building2, Loader2, LockKeyhole, LogIn, User } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { usePartnerAuth } from '../../context/PartnerAuthContext';
import BrandLogo from '../Common/BrandLogo';

function getErrorMessage(error) {
  return error?.response?.data?.error?.message
    || error?.response?.data?.message
    || error?.message
    || 'Não foi possível entrar no Portal do Parceiro. Verifique suas credenciais.';
}

export default function PartnerLoginPage() {
  const { login } = usePartnerAuth();
  const navigate = useNavigate();
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');

  const handleSubmit = async (event) => {
    event.preventDefault();
    setErrorMessage('');

    if (!username.trim() || !password) {
      setErrorMessage('Preencha login e senha.');
      return;
    }

    setLoading(true);
    try {
      const result = await login(username.trim(), password);
      if (result?.success) {
        navigate('/portal-parceiro', { replace: true });
        return;
      }
      setErrorMessage(result?.error?.message || 'Login ou senha inválidos.');
    } catch (error) {
      setErrorMessage(getErrorMessage(error));
    } finally {
      setLoading(false);
    }
  };

  return (
    <main className="min-h-screen bg-gradient-to-br from-[#021c17] via-[#02241d] to-[#011410] flex items-center justify-center p-4 sm:p-6 relative select-none overflow-hidden">
      <div className="absolute top-1/4 left-1/2 -translate-x-1/2 -translate-y-1/2 w-96 h-96 bg-forest-500/10 rounded-full blur-3xl pointer-events-none" />
      <div className="absolute bottom-1/4 right-1/3 w-80 h-80 bg-amber-500/10 rounded-full blur-3xl pointer-events-none" />

      <section className="w-full max-w-md bg-white rounded-2xl border border-slate-200/90 shadow-panel overflow-hidden relative z-10 animate-fade-in">
        <div className="bg-gradient-to-r from-[#022e24] via-[#033c2e] to-[#022e24] text-white px-7 py-6 border-b border-forest-700/60 space-y-3">
          <BrandLogo theme="dark" size="lg" showSubtitle={true} />
          <div className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-full bg-amber-400/15 border border-amber-400/40 text-amber-300 text-[11px] font-bold">
            <Building2 className="w-3.5 h-3.5" />
            <span>Portal do Parceiro • Acesso exclusivo para Óticas</span>
          </div>
        </div>

        <form onSubmit={handleSubmit} className="p-7 space-y-4" noValidate>
          <div>
            <h2 className="text-base font-bold text-slate-900 tracking-tight">Entrar no Portal</h2>
            <p className="text-xs text-slate-500 mt-0.5">
              Utilize o usuário e a senha fornecidos pelo Centro Visão para sua ótica.
            </p>
          </div>

          {errorMessage && (
            <div className="flex items-start gap-2.5 border border-rose-200 bg-rose-50 rounded-xl px-3.5 py-2.5 text-xs font-semibold text-rose-800" role="alert">
              <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-600" />
              <span>{errorMessage}</span>
            </div>
          )}

          <div>
            <label htmlFor="partner-login" className="clinical-label">Login do Parceiro</label>
            <div className="relative">
              <User className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none" />
              <input
                id="partner-login"
                type="text"
                autoComplete="username"
                autoFocus
                value={username}
                onChange={(e) => setUsername(e.target.value)}
                disabled={loading}
                placeholder="Digite seu login"
                className="clinical-input !pl-10"
              />
            </div>
          </div>

          <div>
            <label htmlFor="partner-password" className="clinical-label">Senha</label>
            <div className="relative">
              <LockKeyhole className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none" />
              <input
                id="partner-password"
                type="password"
                autoComplete="current-password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                disabled={loading}
                placeholder="Digite sua senha"
                className="clinical-input !pl-10"
              />
            </div>
          </div>

          <button
            type="submit"
            disabled={loading}
            className="w-full py-2.5 px-4 btn-primary justify-center text-sm"
          >
            {loading ? <Loader2 className="w-4 h-4 animate-spin" /> : <LogIn className="w-4 h-4" />}
            <span>{loading ? 'Entrando...' : 'Acessar Portal'}</span>
          </button>
        </form>
      </section>
    </main>
  );
}
