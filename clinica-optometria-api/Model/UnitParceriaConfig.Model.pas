unit UnitParceriaConfig.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('PARCERIA_CONFIG', 'PCO_ID')]
  TModelParceriaConfig = class(TTabelaBase)
  private
    FId: Integer;
    FParceriaId: Integer;
    FPortalAtivo: SmallInt;
    FPodeEditar: SmallInt;
    FPodeCancelar: SmallInt;
    FVerAgendamentos: SmallInt;
    FVerRelatorios: SmallInt;
    FAtualizadoPor: Integer;
    FAtualizadoEm: TDateTime;
  public
    [TCampo('PCO_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('PCO_PARCERIA_ID', 'INTEGER NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('PCO_PORTAL_ATIVO', 'SMALLINT DEFAULT 0 NOT NULL')]
    property PortalAtivo: SmallInt read FPortalAtivo write FPortalAtivo;
    [TCampo('PCO_PODE_EDITAR', 'SMALLINT DEFAULT 1 NOT NULL')]
    property PodeEditar: SmallInt read FPodeEditar write FPodeEditar;
    [TCampo('PCO_PODE_CANCELAR', 'SMALLINT DEFAULT 1 NOT NULL')]
    property PodeCancelar: SmallInt read FPodeCancelar write FPodeCancelar;
    [TCampo('PCO_VER_AGENDAMENTOS', 'SMALLINT DEFAULT 1 NOT NULL')]
    property VerAgendamentos: SmallInt read FVerAgendamentos write FVerAgendamentos;
    [TCampo('PCO_VER_RELATORIOS', 'SMALLINT DEFAULT 1 NOT NULL')]
    property VerRelatorios: SmallInt read FVerRelatorios write FVerRelatorios;
    [TCampo('PCO_ATUALIZADO_POR', 'INTEGER')]
    property AtualizadoPor: Integer read FAtualizadoPor write FAtualizadoPor;
    [TCampo('PCO_ATUALIZADO_EM', 'TIMESTAMP')]
    property AtualizadoEm: TDateTime read FAtualizadoEm write FAtualizadoEm;
  end;

implementation

end.
