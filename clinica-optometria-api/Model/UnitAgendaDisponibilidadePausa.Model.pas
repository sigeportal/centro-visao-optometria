unit UnitAgendaDisponibilidadePausa.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('AGENDA_DISPONIBILIDADE_PAUSAS', 'ADP_ID')]
  TModelAgendaDisponibilidadePausa = class(TTabelaBase)
  private
    FId: Integer;
    FDisponibilidadeId: Integer;
    FHoraInicio: string;
    FHoraFim: string;
    FMotivo: string;
    FAtivo: SmallInt;
    FCriadoPor: Integer;
    FCriadoEm: TDateTime;
  public
    [TCampo('ADP_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('ADP_DISPONIBILIDADE_ID', 'INTEGER NOT NULL')]
    property DisponibilidadeId: Integer read FDisponibilidadeId write FDisponibilidadeId;
    [TCampo('ADP_HORA_INICIO', 'VARCHAR(5) NOT NULL')]
    property HoraInicio: string read FHoraInicio write FHoraInicio;
    [TCampo('ADP_HORA_FIM', 'VARCHAR(5) NOT NULL')]
    property HoraFim: string read FHoraFim write FHoraFim;
    [TCampo('ADP_MOTIVO', 'VARCHAR(200)')]
    property Motivo: string read FMotivo write FMotivo;
    [TCampo('ADP_ATIVO', 'SMALLINT DEFAULT 1 NOT NULL')]
    property Ativo: SmallInt read FAtivo write FAtivo;
    [TCampo('ADP_CRIADO_POR', 'INTEGER')]
    property CriadoPor: Integer read FCriadoPor write FCriadoPor;
    [TCampo('ADP_CRIADO_EM', 'TIMESTAMP')]
    property CriadoEm: TDateTime read FCriadoEm write FCriadoEm;
  end;

implementation

end.
