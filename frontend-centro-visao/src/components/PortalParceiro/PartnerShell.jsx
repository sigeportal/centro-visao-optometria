import { useEffect, useState } from 'react';
import {
  BarChart3,
  Bell,
  Building2,
  CalendarCheck2,
  CalendarPlus,
  LogOut,
  MapPin,
  Users,
} from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { usePartnerAuth } from '../../context/PartnerAuthContext';
import BrandLogo from '../Common/BrandLogo';
import PartnerUrgentAlertBanner from './PartnerUrgentAlertBanner';
import PartnerUrgentAlertModal from './PartnerUrgentAlertModal';
import PartnerNotificationsDrawer from './PartnerNotificationsDrawer';
import PartnerAgendarTab from './PartnerAgendarTab';
import PartnerAgendamentosTab from './PartnerAgendamentosTab';
import PartnerClientesTab from './PartnerClientesTab';
import PartnerRelatoriosTab from './PartnerRelatoriosTab';

export default function PartnerShell() {
  const navigate = useNavigate();
  const {
    usuario,
    parceria,
    permissoes,
    notificacoes,
    logout,
    refreshNotificacoes,
    confirmarCiencia,
    confirmarCienciaTodas,
  } = usePartnerAuth();

  const [activeTab, setActiveTab] = useState('agendar');
  const [urgentModalOpen, setUrgentModalOpen] = useState(false);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [confirming, setConfirming] = useState(false);
  const [autoShownForCount, setAutoShownForCount] = useState(0);

  const pendentesCount = Number(notificacoes?.total_pendentes || 0);

  useEffect(() => {
    if (pendentesCount > 0 && autoShownForCount === 0) {
      setUrgentModalOpen(true);
      setAutoShownForCount(pendentesCount);
    } else if (pendentesCount === 0) {
      setUrgentModalOpen(false);
      setAutoShownForCount(0);
    }
  }, [pendentesCount, autoShownForCount]);

  const handleConfirmarTodas = async () => {
    if (confirming) return;
    setConfirming(true);
    try {
      await confirmarCienciaTodas();
      setUrgentModalOpen(false);
    } finally {
      setConfirming(false);
    }
  };

  const handleConfirmarUma = async (id) => {
    if (confirming) return;
    setConfirming(true);
    try {
      await confirmarCiencia(id);
    } finally {
      setConfirming(false);
    }
  };

  const handleLogout = () => {
    logout();
    navigate('/portal-parceiro/login', { replace: true });
  };

  const tabs = [
    { id: 'agendar', label: 'Agendar', icon: CalendarPlus, visible: true },
    { id: 'agendamentos', label: 'Agendamentos', icon: CalendarCheck2, visible: Boolean(permissoes?.ver_agendamentos) },
    { id: 'clientes', label: 'Meus Clientes', icon: Users, visible: true },
    { id: 'relatorios', label: 'Relatórios', icon: BarChart3, visible: Boolean(permissoes?.ver_relatorios) },
  ].filter((t) => t.visible);

  useEffect(() => {
    if (!tabs.some((t) => t.id === activeTab)) {
      setActiveTab('agendar');
    }
  }, [activeTab, tabs]);

  return (
    <div className="min-h-screen bg-[#f4f7f6] flex flex-col text-xs">
      {/* Top Header */}
      <header className="bg-gradient-to-r from-[#022b22] to-[#033b2e] text-white border-b border-forest-800 sticky top-0 z-40 shadow-sm">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 h-16 flex items-center justify-between gap-3">
          <div className="flex items-center gap-3 min-w-0">
            <BrandLogo theme="dark" size="sm" showSubtitle={false} />
            <div className="hidden sm:block h-6 w-px bg-forest-700" />
            <div className="min-w-0">
              <div className="flex items-center gap-1.5">
                <span className="text-[10px] font-bold uppercase tracking-wider text-amber-300">
                  Portal do Parceiro
                </span>
                {parceria?.cidade && (
                  <span className="hidden md:inline-flex items-center gap-1 text-[10px] text-forest-200">
                    • <MapPin className="w-3 h-3" /> {parceria.cidade}/{parceria.estado}
                  </span>
                )}
              </div>
              <p className="font-bold text-sm text-white truncate flex items-center gap-1.5">
                <Building2 className="w-3.5 h-3.5 text-emerald-300 shrink-0" />
                <span className="truncate">{parceria?.nome || 'Parceiro'}</span>
              </p>
            </div>
          </div>

          <div className="flex items-center gap-2 sm:gap-3 shrink-0">
            <span className="hidden md:inline text-[11px] text-forest-200 font-medium">
              Olá, <strong className="text-white">{usuario?.nome}</strong>
            </span>

            <button
              type="button"
              onClick={() => setDrawerOpen(true)}
              className={`relative p-2 rounded-xl border transition-colors ${
                pendentesCount > 0
                  ? 'bg-rose-600 border-amber-300 text-white animate-pulse'
                  : 'bg-forest-800/70 border-forest-700 text-forest-100 hover:bg-forest-700'
              }`}
              title="Notificações da ótica"
              aria-label="Notificações da ótica"
            >
              <Bell className="w-4 h-4" />
              {pendentesCount > 0 && (
                <span className="absolute -top-1.5 -right-1.5 min-w-[18px] h-[18px] px-1 rounded-full bg-amber-300 text-slate-950 font-black text-[10px] flex items-center justify-center shadow">
                  {pendentesCount}
                </span>
              )}
            </button>

            <button
              type="button"
              onClick={handleLogout}
              className="px-3 py-1.5 rounded-xl bg-white/10 hover:bg-white/20 border border-white/15 text-white font-bold text-xs flex items-center gap-1.5 transition-colors"
            >
              <LogOut className="w-3.5 h-3.5" />
              <span className="hidden sm:inline">Sair</span>
            </button>
          </div>
        </div>
      </header>

      {/* Banner Alarmoso Global */}
      <PartnerUrgentAlertBanner
        pendentes={notificacoes?.pendentes || []}
        onOpenModal={() => setUrgentModalOpen(true)}
        onConfirmarTodas={handleConfirmarTodas}
        confirming={confirming}
      />

      {/* Navegacao por Abas */}
      <div className="bg-white border-b border-slate-200">
        <div className="max-w-7xl mx-auto px-4 sm:px-6 flex gap-1 overflow-x-auto">
          {tabs.map((tab) => {
            const Icon = tab.icon;
            const active = activeTab === tab.id;
            return (
              <button
                type="button"
                key={tab.id}
                onClick={() => setActiveTab(tab.id)}
                className={`px-4 py-3 font-bold text-xs border-b-2 flex items-center gap-2 whitespace-nowrap transition-colors ${
                  active
                    ? 'border-forest-700 text-forest-900 bg-forest-50/40'
                    : 'border-transparent text-slate-500 hover:text-slate-900 hover:bg-slate-50'
                }`}
              >
                <Icon className="w-4 h-4" />
                <span>{tab.label}</span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Conteudo */}
      <main className="max-w-7xl w-full mx-auto px-4 sm:px-6 py-6 flex-1">
        {activeTab === 'agendar' && (
          <PartnerAgendarTab onAgendamentoConcluido={() => refreshNotificacoes().catch(() => {})} />
        )}

        {activeTab === 'agendamentos' && Boolean(permissoes?.ver_agendamentos) && (
          <PartnerAgendamentosTab onChanged={() => refreshNotificacoes().catch(() => {})} />
        )}

        {activeTab === 'clientes' && (
          <PartnerClientesTab />
        )}

        {activeTab === 'relatorios' && Boolean(permissoes?.ver_relatorios) && (
          <PartnerRelatoriosTab />
        )}
      </main>

      <PartnerUrgentAlertModal
        isOpen={urgentModalOpen}
        pendentes={notificacoes?.pendentes || []}
        onMinimize={() => setUrgentModalOpen(false)}
        onConfirmarTodas={handleConfirmarTodas}
        confirming={confirming}
      />

      <PartnerNotificationsDrawer
        isOpen={drawerOpen}
        onClose={() => setDrawerOpen(false)}
        notificacoes={notificacoes}
        onConfirmarUma={handleConfirmarUma}
        onConfirmarTodas={handleConfirmarTodas}
        confirming={confirming}
      />
    </div>
  );
}
