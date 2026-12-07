import { useCallback, useEffect, useState } from 'react';
import { createPortal } from 'react-dom';
import {
  AlertCircle,
  AlertTriangle,
  Check,
  Copy,
  Globe,
  KeyRound,
  Loader2,
  Pencil,
  Plus,
  Save,
  ShieldCheck,
  Users,
  X,
} from 'lucide-react';
import {
  atualizarStatusUsuarioParceria,
  atualizarUsuarioParceria,
  criarUsuarioParceria,
  obterPortalParceria,
  redefinirSenhaUsuarioParceria,
  salvarPortalParceria,
} from '../../../api/configuracoes';
import ToggleSwitch from '../../Common/ToggleSwitch';

const messageOf = (error, fallback) =>
  error?.response?.data?.error?.message || error?.response?.data?.message || error?.message || fallback;

function formatDateTimePt(value) {
  if (!value) return 'Nunca acessou';
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return String(value);
  return parsed.toLocaleString('pt-BR');
}

const EMPTY_NEW_USER = { nome: '', login: '', senha: '', confirmacao_senha: '' };

export default function GerenciarPortalParceriaModal({
  isOpen,
  parceria,
  onClose,
  onSaved,
}) {
  const [activeTab, setActiveTab] = useState('acesso');
  const [loading, setLoading] = useState(true);
  const [savingConfig, setSavingConfig] = useState(false);
  const [error, setError] = useState('');
  const [successMsg, setSuccessMsg] = useState('');
  const [copiedLink, setCopiedLink] = useState(false);

  const [parceriaInfo, setParceriaInfo] = useState(null);
  const [config, setConfig] = useState({
    portal_ativo: false,
    pode_editar: true,
    pode_cancelar: true,
    ver_agendamentos: true,
    ver_relatorios: true,
  });
  const [procedimentoIds, setProcedimentoIds] = useState([]);
  const [profissionalIds, setProfissionalIds] = useState([]);
  const [procedimentosDisponiveis, setProcedimentosDisponiveis] = useState([]);
  const [profissionaisDisponiveis, setProfissionaisDisponiveis] = useState([]);
  const [usuarios, setUsuarios] = useState([]);

  // Estado da aba Usuarios
  const [showNewUserForm, setShowNewUserForm] = useState(false);
  const [newUserForm, setNewUserForm] = useState(EMPTY_NEW_USER);
  const [savingUser, setSavingUser] = useState(false);
  const [editingUser, setEditingUser] = useState(null); // { id, nome, login }
  const [resetPasswordUser, setResetPasswordUser] = useState(null); // { id, nome, senha, confirmacao_senha }

  const portalUrl = typeof window !== 'undefined'
    ? `${window.location.origin}/portal-parceiro/login`
    : '/portal-parceiro/login';

  const carregarDados = useCallback(async (signal) => {
    if (!parceria?.id) return;
    setLoading(true);
    setError('');
    try {
      const data = await obterPortalParceria(parceria.id, { signal });
      setParceriaInfo(data.parceria || parceria);
      setConfig({
        portal_ativo: Boolean(data.config?.portal_ativo),
        pode_editar: data.config?.pode_editar !== false,
        pode_cancelar: data.config?.pode_cancelar !== false,
        ver_agendamentos: data.config?.ver_agendamentos !== false,
        ver_relatorios: data.config?.ver_relatorios !== false,
      });
      setProcedimentoIds(Array.isArray(data.procedimento_ids) ? data.procedimento_ids.map(Number) : []);
      setProfissionalIds(Array.isArray(data.profissional_ids) ? data.profissional_ids.map(Number) : []);
      setProcedimentosDisponiveis(Array.isArray(data.procedimentos_disponiveis) ? data.procedimentos_disponiveis : []);
      setProfissionaisDisponiveis(Array.isArray(data.profissionais_disponiveis) ? data.profissionais_disponiveis : []);
      setUsuarios(Array.isArray(data.usuarios) ? data.usuarios : []);
    } catch (requestError) {
      if (requestError?.code !== 'ERR_CANCELED') {
        setError(messageOf(requestError, 'Não foi possível carregar as configurações do portal.'));
      }
    } finally {
      setLoading(false);
    }
  }, [parceria]);

  useEffect(() => {
    if (!isOpen || !parceria?.id) return undefined;
    setActiveTab('acesso');
    setSuccessMsg('');
    setShowNewUserForm(false);
    setNewUserForm(EMPTY_NEW_USER);
    setEditingUser(null);
    setResetPasswordUser(null);
    const controller = new AbortController();
    carregarDados(controller.signal);
    return () => controller.abort();
  }, [isOpen, parceria?.id, carregarDados]);

  if (!isOpen || !parceria) return null;

  const semCidadeUf = !String(parceriaInfo?.cidade || '').trim() || !String(parceriaInfo?.estado || '').trim();

  const toggleIdInList = (list, setList, id) => {
    const numId = Number(id);
    setList((prev) => (prev.includes(numId) ? prev.filter((item) => item !== numId) : [...prev, numId]));
  };

  const handleCopyLink = async () => {
    try {
      await navigator.clipboard.writeText(portalUrl);
      setCopiedLink(true);
      window.setTimeout(() => setCopiedLink(false), 2000);
    } catch {
      setError('Não foi possível copiar automaticamente. Copie o link manualmente.');
    }
  };

  const handleSaveConfig = async (event) => {
    event.preventDefault();
    setSavingConfig(true);
    setError('');
    setSuccessMsg('');
    try {
      const updated = await salvarPortalParceria(parceria.id, {
        ...config,
        procedimento_ids: procedimentoIds,
        profissional_ids: profissionalIds,
      });
      setParceriaInfo(updated.parceria || parceriaInfo);
      setSuccessMsg('Configurações do portal salvas com sucesso.');
      onSaved?.();
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível salvar as configurações do portal.'));
    } finally {
      setSavingConfig(false);
    }
  };

  const handleCreateUser = async (event) => {
    event.preventDefault();
    setSavingUser(true);
    setError('');
    setSuccessMsg('');
    try {
      const created = await criarUsuarioParceria(parceria.id, {
        nome: newUserForm.nome.trim(),
        login: newUserForm.login.trim(),
        senha: newUserForm.senha,
        confirmacao_senha: newUserForm.confirmacao_senha,
      });
      setUsuarios((prev) => [...prev, created].sort((a, b) => a.nome.localeCompare(b.nome, 'pt-BR')));
      setNewUserForm(EMPTY_NEW_USER);
      setShowNewUserForm(false);
      setSuccessMsg('Usuário da ótica criado com sucesso.');
      onSaved?.();
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível criar o usuário.'));
    } finally {
      setSavingUser(false);
    }
  };

  const handleUpdateUser = async (event) => {
    event.preventDefault();
    if (!editingUser) return;
    setSavingUser(true);
    setError('');
    setSuccessMsg('');
    try {
      const updated = await atualizarUsuarioParceria(parceria.id, editingUser.id, {
        nome: editingUser.nome.trim(),
        login: editingUser.login.trim(),
      });
      setUsuarios((prev) => prev.map((item) => (item.id === updated.id ? updated : item)));
      setEditingUser(null);
      setSuccessMsg('Usuário atualizado com sucesso.');
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível atualizar o usuário.'));
    } finally {
      setSavingUser(false);
    }
  };

  const handleResetPassword = async (event) => {
    event.preventDefault();
    if (!resetPasswordUser) return;
    setSavingUser(true);
    setError('');
    setSuccessMsg('');
    try {
      await redefinirSenhaUsuarioParceria(parceria.id, resetPasswordUser.id, {
        senha: resetPasswordUser.senha,
        confirmacao_senha: resetPasswordUser.confirmacao_senha,
      });
      setResetPasswordUser(null);
      setSuccessMsg('Senha redefinida com sucesso.');
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível redefinir a senha.'));
    } finally {
      setSavingUser(false);
    }
  };

  const handleToggleUserStatus = async (userItem) => {
    const action = userItem.ativo ? 'inativar' : 'reativar';
    if (!window.confirm(`${action[0].toUpperCase()}${action.slice(1)} o usuário “${userItem.nome}”?`)) return;
    setError('');
    setSuccessMsg('');
    try {
      const updated = await atualizarStatusUsuarioParceria(parceria.id, userItem.id, !userItem.ativo);
      setUsuarios((prev) => prev.map((item) => (item.id === updated.id ? updated : item)));
      setSuccessMsg(`Usuário ${userItem.ativo ? 'inativado' : 'reativado'} com sucesso.`);
      onSaved?.();
    } catch (requestError) {
      setError(messageOf(requestError, `Não foi possível ${action} o usuário.`));
    }
  };

  return createPortal(
    <div className="fixed inset-0 z-[999999] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto">
      <div className="relative bg-white w-full max-w-4xl max-h-[92vh] flex flex-col rounded-2xl border border-slate-200/90 shadow-modal overflow-hidden my-auto animate-fade-in text-xs">
        {/* Header */}
        <div className="shrink-0 bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 sm:px-6 py-4 flex items-center justify-between border-b border-forest-800">
          <div className="flex items-center space-x-3">
            <div className="w-9 h-9 rounded-xl bg-forest-800/80 border border-forest-600/40 text-amber-400 flex items-center justify-center shrink-0">
              <Globe className="w-4 h-4" />
            </div>
            <div>
              <span className="text-[10px] font-bold uppercase tracking-wider text-amber-400 block">
                PORTAL DO PARCEIRO
              </span>
              <h3 className="font-bold text-white text-base tracking-tight mt-0.5">
                {parceriaInfo?.nome || parceria.nome}
              </h3>
              <p className="text-[11px] text-forest-200/80">
                {parceriaInfo?.cidade ? `${parceriaInfo.cidade}${parceriaInfo.estado ? ` - ${parceriaInfo.estado}` : ''}` : 'Cidade/UF não informados'}
              </p>
            </div>
          </div>

          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-lg text-forest-200 hover:text-white hover:bg-white/10 transition-colors"
            title="Fechar"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Subtabs */}
        <div className="shrink-0 px-5 sm:px-6 pt-3 bg-slate-50/80 border-b border-slate-200 flex gap-2">
          <button
            type="button"
            onClick={() => { setActiveTab('acesso'); setError(''); setSuccessMsg(''); }}
            className={`px-4 py-2 font-bold rounded-t-xl border border-b-0 flex items-center gap-1.5 transition-colors ${
              activeTab === 'acesso'
                ? 'bg-white text-forest-900 border-slate-200'
                : 'bg-transparent text-slate-500 border-transparent hover:text-slate-800'
            }`}
          >
            <ShieldCheck className="w-3.5 h-3.5" />
            <span>Acesso &amp; Permissões</span>
          </button>
          <button
            type="button"
            onClick={() => { setActiveTab('usuarios'); setError(''); setSuccessMsg(''); }}
            className={`px-4 py-2 font-bold rounded-t-xl border border-b-0 flex items-center gap-1.5 transition-colors ${
              activeTab === 'usuarios'
                ? 'bg-white text-forest-900 border-slate-200'
                : 'bg-transparent text-slate-500 border-transparent hover:text-slate-800'
            }`}
          >
            <Users className="w-3.5 h-3.5" />
            <span>Usuários da Ótica ({usuarios.length})</span>
          </button>
        </div>

        {/* Body */}
        <div className="p-5 sm:p-6 overflow-y-auto flex-1 space-y-4">
          {error && (
            <div className="p-3 rounded-xl border border-rose-200 bg-rose-50 text-rose-800 font-bold flex items-center gap-2" role="alert">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{error}</span>
            </div>
          )}

          {successMsg && (
            <div className="p-3 rounded-xl border border-emerald-200 bg-emerald-50 text-emerald-800 font-bold flex items-center gap-2" role="status">
              <Check className="w-4 h-4 shrink-0" />
              <span>{successMsg}</span>
            </div>
          )}

          {loading ? (
            <div className="py-12 flex justify-center items-center gap-2 font-semibold text-slate-600">
              <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
              <span>Carregando configurações do portal...</span>
            </div>
          ) : activeTab === 'acesso' ? (
            <form onSubmit={handleSaveConfig} className="space-y-5">
              {semCidadeUf && (
                <div className="p-3.5 rounded-xl border border-amber-300 bg-amber-50 text-amber-900 flex items-start gap-2.5">
                  <AlertTriangle className="w-4 h-4 shrink-0 mt-0.5 text-amber-600" />
                  <div>
                    <p className="font-bold">Cidade e Estado obrigatórios para ativar o portal</p>
                    <p className="text-[11px] text-amber-800 mt-0.5">
                      Edite o cadastro desta parceria e selecione a Cidade e o Estado para que ela visualize as agendas abertas da sua cidade.
                    </p>
                  </div>
                </div>
              )}

              {/* Ativar portal + link */}
              <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                <div className="flex items-center justify-between p-4 bg-slate-50/70 border border-slate-200/80 rounded-xl">
                  <div className="pr-3">
                    <h4 className="font-bold text-slate-900">Ativar Portal do Parceiro</h4>
                    <p className="text-[11px] text-slate-500 mt-0.5">
                      Libera o login dos usuários desta ótica no portal externo.
                    </p>
                  </div>
                  <ToggleSwitch
                    checked={config.portal_ativo}
                    onChange={(checked) => setConfig((prev) => ({ ...prev, portal_ativo: checked }))}
                    activeColor="bg-forest-700"
                    ariaLabel="Ativar Portal do Parceiro"
                  />
                </div>

                <div className="p-4 bg-slate-50/70 border border-slate-200/80 rounded-xl space-y-1.5">
                  <label className="clinical-label mb-0">Link de acesso do lojista</label>
                  <div className="flex gap-2">
                    <input
                      type="text"
                      readOnly
                      value={portalUrl}
                      className="clinical-input font-mono text-[11px] bg-white"
                    />
                    <button
                      type="button"
                      onClick={handleCopyLink}
                      className="btn-secondary shrink-0 px-3"
                    >
                      {copiedLink ? <Check className="w-3.5 h-3.5 text-emerald-700" /> : <Copy className="w-3.5 h-3.5" />}
                      <span>{copiedLink ? 'Copiado' : 'Copiar'}</span>
                    </button>
                  </div>
                </div>
              </div>

              {/* Procedimentos permitidos */}
              <div className="p-4 border border-slate-200/80 rounded-xl space-y-2.5">
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <h4 className="font-bold text-slate-900">Procedimentos Permitidos</h4>
                    <p className="text-[11px] text-slate-400">Selecione os procedimentos que a ótica poderá agendar.</p>
                  </div>
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setProcedimentoIds(procedimentosDisponiveis.map((p) => Number(p.id)))}
                      className="text-[11px] font-bold text-forest-800 hover:underline"
                    >
                      Marcar todos
                    </button>
                    <span className="text-slate-300">|</span>
                    <button
                      type="button"
                      onClick={() => setProcedimentoIds([])}
                      className="text-[11px] font-bold text-slate-500 hover:underline"
                    >
                      Limpar
                    </button>
                  </div>
                </div>

                {procedimentosDisponiveis.length === 0 ? (
                  <p className="text-slate-400 italic">Nenhum procedimento ativo cadastrado.</p>
                ) : (
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2">
                    {procedimentosDisponiveis.map((proc) => {
                      const checked = procedimentoIds.includes(Number(proc.id));
                      return (
                        <label
                          key={proc.id}
                          className={`flex items-center gap-2.5 p-2.5 rounded-xl border cursor-pointer transition-colors ${
                            checked
                              ? 'border-forest-600 bg-forest-50/60 text-forest-950'
                              : 'border-slate-200 bg-white text-slate-700 hover:bg-slate-50'
                          }`}
                        >
                          <input
                            type="checkbox"
                            checked={checked}
                            onChange={() => toggleIdInList(procedimentoIds, setProcedimentoIds, proc.id)}
                            className="rounded border-slate-300 text-forest-700 focus:ring-forest-700"
                          />
                          <div className="min-w-0">
                            <span className="block font-semibold truncate">{proc.nome}</span>
                            <span className="block text-[10px] text-slate-400">{proc.duracao_minutos} min</span>
                          </div>
                        </label>
                      );
                    })}
                  </div>
                )}
              </div>

              {/* Profissionais permitidos */}
              <div className="p-4 border border-slate-200/80 rounded-xl space-y-2.5">
                <div className="flex items-center justify-between gap-2">
                  <div>
                    <h4 className="font-bold text-slate-900">Profissionais Permitidos</h4>
                    <p className="text-[11px] text-slate-400">Escolha quais optometristas estarão disponíveis para esta ótica.</p>
                  </div>
                  <div className="flex gap-2">
                    <button
                      type="button"
                      onClick={() => setProfissionalIds(profissionaisDisponiveis.map((p) => Number(p.id)))}
                      className="text-[11px] font-bold text-forest-800 hover:underline"
                    >
                      Marcar todos
                    </button>
                    <span className="text-slate-300">|</span>
                    <button
                      type="button"
                      onClick={() => setProfissionalIds([])}
                      className="text-[11px] font-bold text-slate-500 hover:underline"
                    >
                      Limpar
                    </button>
                  </div>
                </div>

                {profissionaisDisponiveis.length === 0 ? (
                  <p className="text-slate-400 italic">Nenhum profissional ativo habilitado para atendimento.</p>
                ) : (
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2">
                    {profissionaisDisponiveis.map((prof) => {
                      const checked = profissionalIds.includes(Number(prof.id));
                      return (
                        <label
                          key={prof.id}
                          className={`flex items-center gap-2.5 p-2.5 rounded-xl border cursor-pointer transition-colors ${
                            checked
                              ? 'border-forest-600 bg-forest-50/60 text-forest-950'
                              : 'border-slate-200 bg-white text-slate-700 hover:bg-slate-50'
                          }`}
                        >
                          <input
                            type="checkbox"
                            checked={checked}
                            onChange={() => toggleIdInList(profissionalIds, setProfissionalIds, prof.id)}
                            className="rounded border-slate-300 text-forest-700 focus:ring-forest-700"
                          />
                          <span className="font-semibold truncate">{prof.nome}</span>
                        </label>
                      );
                    })}
                  </div>
                )}
              </div>

              {/* Permissões */}
              <div className="p-4 border border-slate-200/80 rounded-xl space-y-3">
                <h4 className="font-bold text-slate-900">Permissões no Portal</h4>
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                  {[
                    ['pode_editar', 'Pode editar agendamentos', 'Permite reagendar ou ajustar observações antes do atendimento.'],
                    ['pode_cancelar', 'Pode cancelar agendamentos', 'Permite cancelar agendamentos ainda não iniciados.'],
                    ['ver_agendamentos', 'Visualizar aba Agendamentos', 'Exibe a aba com os agendamentos futuros e atuais da ótica.'],
                    ['ver_relatorios', 'Visualizar aba Relatórios', 'Exibe a aba de relatórios operacionais (sem valores financeiros).'],
                  ].map(([key, title, desc]) => (
                    <div key={key} className="flex items-center justify-between p-3 bg-slate-50/70 border border-slate-200/70 rounded-xl">
                      <div className="pr-3">
                        <span className="block font-bold text-slate-800">{title}</span>
                        <span className="block text-[10.5px] text-slate-400 mt-0.5">{desc}</span>
                      </div>
                      <ToggleSwitch
                        checked={Boolean(config[key])}
                        onChange={(checked) => setConfig((prev) => ({ ...prev, [key]: checked }))}
                        activeColor="bg-forest-700"
                        ariaLabel={title}
                      />
                    </div>
                  ))}
                </div>
              </div>

              <div className="pt-2 border-t border-slate-100 flex justify-end gap-2">
                <button type="button" onClick={onClose} className="btn-secondary" disabled={savingConfig}>
                  Fechar
                </button>
                <button type="submit" className="btn-primary" disabled={savingConfig}>
                  {savingConfig ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Save className="w-3.5 h-3.5" />}
                  <span>{savingConfig ? 'Salvando...' : 'Salvar Configurações'}</span>
                </button>
              </div>
            </form>
          ) : (
            <div className="space-y-4">
              <div className="flex items-center justify-between gap-3">
                <div>
                  <h4 className="font-bold text-slate-900">Usuários da Ótica</h4>
                  <p className="text-[11px] text-slate-400">
                    Crie um ou mais logins para os atendentes/lojistas acessarem o Portal do Parceiro.
                  </p>
                </div>
                {!showNewUserForm && (
                  <button
                    type="button"
                    onClick={() => { setShowNewUserForm(true); setEditingUser(null); setResetPasswordUser(null); setError(''); }}
                    className="btn-primary"
                  >
                    <Plus className="w-3.5 h-3.5" />
                    <span>Novo Usuário</span>
                  </button>
                )}
              </div>

              {showNewUserForm && (
                <form onSubmit={handleCreateUser} className="p-4 rounded-xl border border-forest-200 bg-forest-50/40 space-y-3">
                  <h5 className="font-bold text-forest-950">Cadastrar Novo Usuário</h5>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label className="clinical-label">Nome <span className="text-rose-500">*</span></label>
                      <input
                        type="text"
                        required
                        maxLength={120}
                        placeholder="Ex.: Maria (Ótica Safira)"
                        value={newUserForm.nome}
                        onChange={(e) => setNewUserForm((prev) => ({ ...prev, nome: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                    <div>
                      <label className="clinical-label">Login de acesso <span className="text-rose-500">*</span></label>
                      <input
                        type="text"
                        required
                        minLength={3}
                        maxLength={60}
                        placeholder="Ex.: oticasafira"
                        value={newUserForm.login}
                        onChange={(e) => setNewUserForm((prev) => ({ ...prev, login: e.target.value.replace(/\s+/g, '').toLowerCase() }))}
                        className="clinical-input font-mono"
                      />
                    </div>
                    <div>
                      <label className="clinical-label">Senha (mín. 8 caracteres) <span className="text-rose-500">*</span></label>
                      <input
                        type="password"
                        required
                        minLength={8}
                        value={newUserForm.senha}
                        onChange={(e) => setNewUserForm((prev) => ({ ...prev, senha: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                    <div>
                      <label className="clinical-label">Confirmar Senha <span className="text-rose-500">*</span></label>
                      <input
                        type="password"
                        required
                        minLength={8}
                        value={newUserForm.confirmacao_senha}
                        onChange={(e) => setNewUserForm((prev) => ({ ...prev, confirmacao_senha: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                  </div>
                  <div className="flex justify-end gap-2">
                    <button
                      type="button"
                      onClick={() => { setShowNewUserForm(false); setNewUserForm(EMPTY_NEW_USER); }}
                      className="btn-secondary"
                      disabled={savingUser}
                    >
                      Cancelar
                    </button>
                    <button type="submit" className="btn-primary" disabled={savingUser}>
                      {savingUser ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Save className="w-3.5 h-3.5" />}
                      <span>Criar Usuário</span>
                    </button>
                  </div>
                </form>
              )}

              {editingUser && (
                <form onSubmit={handleUpdateUser} className="p-4 rounded-xl border border-slate-200 bg-slate-50 space-y-3">
                  <h5 className="font-bold text-slate-900">Editar Usuário</h5>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label className="clinical-label">Nome <span className="text-rose-500">*</span></label>
                      <input
                        type="text"
                        required
                        maxLength={120}
                        value={editingUser.nome}
                        onChange={(e) => setEditingUser((prev) => ({ ...prev, nome: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                    <div>
                      <label className="clinical-label">Login <span className="text-rose-500">*</span></label>
                      <input
                        type="text"
                        required
                        minLength={3}
                        maxLength={60}
                        value={editingUser.login}
                        onChange={(e) => setEditingUser((prev) => ({ ...prev, login: e.target.value.replace(/\s+/g, '').toLowerCase() }))}
                        className="clinical-input font-mono"
                      />
                    </div>
                  </div>
                  <div className="flex justify-end gap-2">
                    <button type="button" onClick={() => setEditingUser(null)} className="btn-secondary" disabled={savingUser}>
                      Cancelar
                    </button>
                    <button type="submit" className="btn-primary" disabled={savingUser}>
                      {savingUser ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <Save className="w-3.5 h-3.5" />}
                      <span>Salvar Alterações</span>
                    </button>
                  </div>
                </form>
              )}

              {resetPasswordUser && (
                <form onSubmit={handleResetPassword} className="p-4 rounded-xl border border-amber-200 bg-amber-50/50 space-y-3">
                  <h5 className="font-bold text-slate-900">Redefinir Senha — {resetPasswordUser.nome}</h5>
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
                    <div>
                      <label className="clinical-label">Nova Senha (mín. 8 caracteres) <span className="text-rose-500">*</span></label>
                      <input
                        type="password"
                        required
                        minLength={8}
                        value={resetPasswordUser.senha}
                        onChange={(e) => setResetPasswordUser((prev) => ({ ...prev, senha: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                    <div>
                      <label className="clinical-label">Confirmar Nova Senha <span className="text-rose-500">*</span></label>
                      <input
                        type="password"
                        required
                        minLength={8}
                        value={resetPasswordUser.confirmacao_senha}
                        onChange={(e) => setResetPasswordUser((prev) => ({ ...prev, confirmacao_senha: e.target.value }))}
                        className="clinical-input"
                      />
                    </div>
                  </div>
                  <div className="flex justify-end gap-2">
                    <button type="button" onClick={() => setResetPasswordUser(null)} className="btn-secondary" disabled={savingUser}>
                      Cancelar
                    </button>
                    <button type="submit" className="btn-primary" disabled={savingUser}>
                      {savingUser ? <Loader2 className="w-3.5 h-3.5 animate-spin" /> : <KeyRound className="w-3.5 h-3.5" />}
                      <span>Atualizar Senha</span>
                    </button>
                  </div>
                </form>
              )}

              <div className="border border-slate-200 rounded-xl overflow-x-auto">
                <table className="clinical-table min-w-[600px]">
                  <thead>
                    <tr>
                      <th className="py-2.5 px-4 text-left">Nome</th>
                      <th className="py-2.5 px-3 text-left">Login</th>
                      <th className="py-2.5 px-3 text-left">Último Acesso</th>
                      <th className="py-2.5 px-3 text-center">Status</th>
                      <th className="py-2.5 px-4 text-right">Ações</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100">
                    {usuarios.length === 0 ? (
                      <tr>
                        <td colSpan={5} className="py-8 text-center text-slate-400">
                          Nenhum usuário cadastrado para esta ótica.
                        </td>
                      </tr>
                    ) : (
                      usuarios.map((userItem) => (
                        <tr key={userItem.id} className="hover:bg-slate-50/70">
                          <td className="py-3 px-4 font-bold text-slate-900">{userItem.nome}</td>
                          <td className="py-3 px-3 font-mono text-slate-700">{userItem.login}</td>
                          <td className="py-3 px-3 text-[11px] text-slate-500">{formatDateTimePt(userItem.ultimo_login_em)}</td>
                          <td className="py-3 px-3 text-center">
                            <span className={userItem.ativo ? 'badge-confirmed' : 'badge-neutral'}>
                              {userItem.ativo ? 'Ativo' : 'Inativo'}
                            </span>
                          </td>
                          <td className="py-3 px-4">
                            <div className="flex justify-end gap-1.5">
                              <button
                                type="button"
                                onClick={() => {
                                  setEditingUser({ id: userItem.id, nome: userItem.nome, login: userItem.login });
                                  setResetPasswordUser(null);
                                  setShowNewUserForm(false);
                                }}
                                className="btn-secondary py-1 px-2 text-[11px]"
                                title="Editar usuário"
                              >
                                <Pencil className="w-3 h-3" />
                                <span>Editar</span>
                              </button>
                              <button
                                type="button"
                                onClick={() => {
                                  setResetPasswordUser({ id: userItem.id, nome: userItem.nome, senha: '', confirmacao_senha: '' });
                                  setEditingUser(null);
                                  setShowNewUserForm(false);
                                }}
                                className="btn-secondary py-1 px-2 text-[11px]"
                                title="Redefinir senha"
                              >
                                <KeyRound className="w-3 h-3" />
                                <span>Senha</span>
                              </button>
                              <button
                                type="button"
                                onClick={() => handleToggleUserStatus(userItem)}
                                className="btn-secondary py-1 px-2 text-[11px]"
                              >
                                {userItem.ativo ? 'Inativar' : 'Reativar'}
                              </button>
                            </div>
                          </td>
                        </tr>
                      ))
                    )}
                  </tbody>
                </table>
              </div>

              <div className="pt-2 border-t border-slate-100 flex justify-end">
                <button type="button" onClick={onClose} className="btn-secondary">
                  Fechar
                </button>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>,
    document.body,
  );
}
