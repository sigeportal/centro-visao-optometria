unit UnitAgendaDisponibilidade.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('AGENDA_DISPONIBILIDADE', 'ADI_ID')]
  TModelAgendaDisponibilidade = class(TTabelaBase)
  private
    FId: Integer;
    FProfissionalId: Integer;
    FData: TDate;
    FHoraInicio: string;
    FHoraFim: string;
    FCidade: string;
    FUf: string;
    FCidadeNorm: string;
    FParceriaId: Integer;
    FStatus: string;
    FObservacao: string;
    FCriadoPor: Integer;
    FCriadoEm: TDateTime;
  public
    [TCampo('ADI_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('ADI_PROFISSIONAL_ID', 'INTEGER NOT NULL')]
    property ProfissionalId: Integer read FProfissionalId write FProfissionalId;
    [TCampo('ADI_DATA', 'DATE NOT NULL')]
    property Data: TDate read FData write FData;
    [TCampo('ADI_HORA_INICIO', 'VARCHAR(5) NOT NULL')]
    property HoraInicio: string read FHoraInicio write FHoraInicio;
    [TCampo('ADI_HORA_FIM', 'VARCHAR(5) NOT NULL')]
    property HoraFim: string read FHoraFim write FHoraFim;
    [TCampo('ADI_CIDADE', 'VARCHAR(100) NOT NULL')]
    property Cidade: string read FCidade write FCidade;
    [TCampo('ADI_UF', 'VARCHAR(2) NOT NULL')]
    property Uf: string read FUf write FUf;
    [TCampo('ADI_CIDADE_NORM', 'VARCHAR(100) NOT NULL')]
    property CidadeNorm: string read FCidadeNorm write FCidadeNorm;
    [TCampo('ADI_PARCERIA_ID', 'INTEGER DEFAULT 0 NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('ADI_STATUS', 'VARCHAR(20) NOT NULL')]
    property Status: string read FStatus write FStatus;
    [TCampo('ADI_OBSERVACAO', 'VARCHAR(500)')]
    property Observacao: string read FObservacao write FObservacao;
    [TCampo('ADI_CRIADO_POR', 'INTEGER')]
    property CriadoPor: Integer read FCriadoPor write FCriadoPor;
    [TCampo('ADI_CRIADO_EM', 'TIMESTAMP')]
    property CriadoEm: TDateTime read FCriadoEm write FCriadoEm;
  end;

implementation

end.
