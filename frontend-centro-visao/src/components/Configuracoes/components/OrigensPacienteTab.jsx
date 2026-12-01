import { useCallback, useEffect, useMemo, useState } from 'react';
import { createPortal } from 'react-dom';
import { AlertCircle, Info, Loader2, Megaphone, Plus, RefreshCw, Save, Search, X } from 'lucide-react';
import {
  atualizarOrigemPaciente,
  atualizarStatusOrigemPaciente,
  criarOrigemPaciente,
  listarOrigensPaciente,
} from '../../../api/configuracoes';

const EMPTY_FORM = { nome: '', ativo: true };
const messageOf = (error, fallback) => error?.response?.data?.error?.message || error?.message || fallback;

function OrigemModal({ form, setForm, saving, error, onClose, onSubmit }) {
  return createPortal(
    <div className="fixed inset-0 z-[2147483647] w-screen h-[100dvh] bg-slate-900/60 backdrop-blur-sm flex items-center justify-center p-3 sm:p-6 overflow-y-auto isolate">
      <div className="relative bg-white border border-slate-200/90 rounded-2xl shadow-modal w-full max-w-md overflow-hidden my-auto animate-fade-in text-xs">
        <div className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white px-5 sm:px-6 py-4 flex items-center justify-between border-b border-forest-800">
          <div>
            <p className="text-[10px] font-bold uppercase tracking-wider text-amber-400">Cadastro de Pacientes</p>
            <h3 className="text-base font-bold text-white mt-0.5">
              {form.id ? 'Editar Opção' : 'Nova Opção'}
            </h3>
            <p className="text-[11px] text-forest-200/80">Canal de como o paciente conheceu a clínica.</p>
          </div>
          <button
            type="button"
            onClick={onClose}
            disabled={saving}
            className="p-1.5 rounded-lg text-forest-200 hover:text-white hover:bg-white/10 transition-colors"
            title="Fechar"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <form onSubmit={onSubmit} className="p-5 sm:p-6 space-y-4 text-xs">
          {error && (
            <div className="p-3 rounded-xl border border-rose-200 bg-rose-50 text-rose-800 font-bold flex gap-2" role="alert">
              <AlertCircle className="w-4 h-4 shrink-0" />
              <span>{error}</span>
            </div>
          )}

          <label className="block">
            <span className="clinical-label">
              Nome da opção <span className="text-rose-500">*</span>
            </span>
            <input
              required
              maxLength={100}
              placeholder="Ex.: Indicação, Instagram, Google, Panfleto..."
              value={form.nome}
              onChange={(event) => setForm((current) => ({ ...current, nome: event.target.value }))}
              className="clinical-input mt-1 font-medium"
            />
          </label>

          <label className="flex items-center gap-2.5 p-3.5 bg-slate-50/70 border border-slate-200/80 rounded-xl font-bold text-xs text-slate-800 cursor-pointer">
            <input
              type="checkbox"
              checked={Boolean(form.ativo)}
              onChange={(event) => setForm((current) => ({ ...current, ativo: event.target.checked }))}
              className="w-4 h-4 rounded text-forest-700 focus:ring-forest-500"
            />
            <span>Opção ativa para seleção no cadastro</span>
          </label>

          <div className="pt-3 border-t border-slate-100 flex justify-end gap-2">
            <button
              type="button"
              onClick={onClose}
              disabled={saving}
              className="btn-secondary"
            >
              Cancelar
            </button>
            <button
              type="submit"
              disabled={saving}
              className="btn-primary"
            >
              {saving ? <Loader2 className="w-4 h-4 animate-spin" /> : <Save className="w-4 h-4" />}
              <span>Salvar</span>
            </button>
          </div>
        </form>
      </div>
    </div>,
    document.body,
  );
}

export default function OrigensPacienteTab({ onShowSuccess }) {
  const [items, setItems] = useState([]);
  const [search, setSearch] = useState('');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [form, setForm] = useState(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      setItems(await listarOrigensPaciente());
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível carregar as opções de origem.'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const filtered = useMemo(() => {
    const q = search.trim().toLocaleLowerCase('pt-BR');
    return q ? items.filter((item) => String(item.nome || '').toLocaleLowerCase('pt-BR').includes(q)) : items;
  }, [items, search]);

  const save = async (event) => {
    event.preventDefault();
    setSaving(true);
    setError('');
    try {
      const payload = { nome: form.nome.trim() };
      const saved = form.id
        ? await atualizarOrigemPaciente(form.id, payload)
        : await criarOrigemPaciente(payload);
      if (Boolean(saved.ativo) !== Boolean(form.ativo)) {
        await atualizarStatusOrigemPaciente(saved.id, Boolean(form.ativo));
      }
      setForm(null);
      await load();
      onShowSuccess();
    } catch (requestError) {
      setError(messageOf(requestError, 'Não foi possível salvar a opção.'));
    } finally {
      setSaving(false);
    }
  };

  const toggle = async (item) => {
    const action = item.ativo ? 'inativar' : 'reativar';
    if (!window.confirm(`${action[0].toUpperCase()}${action.slice(1)} a opção “${item.nome}”?`)) return;
    try {
      await atualizarStatusOrigemPaciente(item.id, !item.ativo);
      await load();
      onShowSuccess();
    } catch (requestError) {
      setError(messageOf(requestError, `Não foi possível ${action} a opção.`));
    }
  };

  return (
    <div className="space-y-4 animate-fade-in text-xs">
      <div className="clinical-panel p-4 sm:p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h3 className="font-bold text-sm text-slate-900 tracking-tight">Como o Paciente Conheceu a Clínica</h3>
          <p className="text-[11px] text-slate-400 mt-0.5">
            Defina as opções pré-cadastradas exibidas no campo &quot;Como conheceu a clínica?&quot; do cadastro de pacientes.
          </p>
        </div>
        <div className="flex flex-col sm:flex-row gap-2">
          <div className="relative">
            <Search className="w-4 h-4 text-slate-400 absolute left-3.5 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              value={search}
              onChange={(event) => setSearch(event.target.value)}
              placeholder="Buscar opção..."
              className="clinical-input !pl-10 w-full sm:w-56"
            />
          </div>
          <button
            type="button"
            onClick={() => { setForm({ ...EMPTY_FORM }); setError(''); }}
            className="btn-primary"
          >
            <Plus className="w-4 h-4" />
            <span>Nova Opção</span>
          </button>
        </div>
      </div>

      <div className="p-3.5 rounded-2xl border border-forest-200/80 bg-forest-50/60 text-forest-900 text-[11px] flex items-start gap-2.5">
        <Info className="w-4 h-4 text-forest-700 shrink-0 mt-0.5" />
        <span>
          A opção geral <strong>&quot;Não sabe / Não lembra / Não quis informar&quot;</strong> já é disponibilizada automaticamente em todos os cadastros para casos em que o paciente não souber ou preferir não informar.
        </span>
      </div>

      {error && !form && (
        <div className="p-3.5 rounded-2xl border border-rose-200 bg-rose-50 text-rose-800 text-xs font-bold flex items-center gap-2" role="alert">
          <AlertCircle className="w-4 h-4 shrink-0" />
          <span>{error}</span>
        </div>
      )}

      <div className="clinical-panel overflow-x-auto shadow-hairline">
        {loading ? (
          <div className="py-12 flex justify-center items-center gap-2 text-xs font-semibold text-slate-600">
            <Loader2 className="w-4 h-4 animate-spin text-forest-700" />
            <span>Carregando opções...</span>
          </div>
        ) : (
          <table className="clinical-table min-w-[560px]">
            <thead>
              <tr>
                <th className="py-3 px-5 text-left">Opção de origem</th>
                <th className="py-3 px-3 text-center">Status</th>
                <th className="py-3 px-5 text-right">Ações</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {filtered.length === 0 ? (
                <tr>
                  <td colSpan={3} className="py-10 text-center text-slate-400 font-medium">
                    Nenhuma opção encontrada.
                  </td>
                </tr>
              ) : (
                filtered.map((item) => (
                  <tr key={item.id} className="hover:bg-forest-50/20 transition-colors">
                    <td className="py-3.5 px-5 font-bold text-slate-900">
                      <span className="flex items-center gap-2">
                        <Megaphone className="w-4 h-4 text-forest-700 shrink-0" />
                        <span>{item.nome}</span>
                      </span>
                    </td>
                    <td className="py-3.5 px-3 text-center">
                      <span className={item.ativo ? 'badge-confirmed' : 'badge-neutral'}>
                        {item.ativo ? 'Ativo' : 'Inativo'}
                      </span>
                    </td>
                    <td className="py-3.5 px-5">
                      <div className="flex justify-end gap-1.5">
                        <button
                          type="button"
                          onClick={() => { setForm({ ...item }); setError(''); }}
                          className="btn-secondary py-1 px-2.5 text-xs"
                        >
                          Editar
                        </button>
                        <button
                          type="button"
                          onClick={() => toggle(item)}
                          className="btn-secondary py-1 px-2.5 text-xs"
                        >
                          {item.ativo ? 'Inativar' : 'Reativar'}
                        </button>
                      </div>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        )}
      </div>

      {!loading && (
        <button
          type="button"
          onClick={load}
          className="text-xs font-bold uppercase tracking-wider text-forest-800 hover:text-forest-900 flex items-center gap-1.5 transition-colors"
        >
          <RefreshCw className="w-3.5 h-3.5" />
          <span>Atualizar lista</span>
        </button>
      )}

      {form && (
        <OrigemModal
          form={form}
          setForm={setForm}
          saving={saving}
          error={error}
          onClose={() => !saving && setForm(null)}
          onSubmit={save}
        />
      )}
    </div>
  );
}
