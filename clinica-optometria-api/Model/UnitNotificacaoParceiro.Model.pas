unit UnitNotificacaoParceiro.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('NOTIFICACOES_PARCEIRO', 'NPA_ID')]
  TModelNotificacaoParceiro = class(TTabelaBase)
  private
    FId: Integer;
    FParceriaId: Integer;
    FTipo: string;
    FNivel: string;
    FTitulo: string;
    FMensagem: string;
    FAgendamentoId: Integer;
    FDisponibilidadeId: Integer;
    FCriadaEm: TDateTime;
    FLidaEm: TDateTime;
    FLidaPorUsuarioId: Integer;
    FLidaPorNome: string;
  public
    [TCampo('NPA_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('NPA_PARCERIA_ID', 'INTEGER NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('NPA_TIPO', 'VARCHAR(40) NOT NULL')]
    property Tipo: string read FTipo write FTipo;
    [TCampo('NPA_NIVEL', 'VARCHAR(20) NOT NULL')]
    property Nivel: string read FNivel write FNivel;
    [TCampo('NPA_TITULO', 'VARCHAR(160) NOT NULL')]
    property Titulo: string read FTitulo write FTitulo;
    [TCampo('NPA_MENSAGEM', 'VARCHAR(1000) NOT NULL')]
    property Mensagem: string read FMensagem write FMensagem;
    [TCampo('NPA_AGENDAMENTO_ID', 'INTEGER DEFAULT 0')]
    property AgendamentoId: Integer read FAgendamentoId write FAgendamentoId;
    [TCampo('NPA_DISPONIBILIDADE_ID', 'INTEGER DEFAULT 0')]
    property DisponibilidadeId: Integer read FDisponibilidadeId write FDisponibilidadeId;
    [TCampo('NPA_CRIADA_EM', 'TIMESTAMP NOT NULL')]
    property CriadaEm: TDateTime read FCriadaEm write FCriadaEm;
    [TCampo('NPA_LIDA_EM', 'TIMESTAMP')]
    property LidaEm: TDateTime read FLidaEm write FLidaEm;
    [TCampo('NPA_LIDA_POR_USUARIO_ID', 'INTEGER DEFAULT 0')]
    property LidaPorUsuarioId: Integer read FLidaPorUsuarioId write FLidaPorUsuarioId;
    [TCampo('NPA_LIDA_POR_NOME', 'VARCHAR(120)')]
    property LidaPorNome: string read FLidaPorNome write FLidaPorNome;
  end;

implementation

end.
