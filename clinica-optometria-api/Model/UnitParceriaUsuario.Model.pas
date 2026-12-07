unit UnitParceriaUsuario.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('PARCERIA_USUARIOS', 'PUS_ID')]
  TModelParceriaUsuario = class(TTabelaBase)
  private
    FId: Integer;
    FParceriaId: Integer;
    FNomeUsuario: string;
    FLogin: string;
    FSenha: string;
    FAtivo: SmallInt;
    FCriadoEm: TDateTime;
    FUltimoLoginEm: TDateTime;
  public
    [TCampo('PUS_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;
    [TCampo('PUS_PARCERIA_ID', 'INTEGER NOT NULL')]
    property ParceriaId: Integer read FParceriaId write FParceriaId;
    [TCampo('PUS_NOME', 'VARCHAR(120) NOT NULL')]
    property NomeUsuario: string read FNomeUsuario write FNomeUsuario;
    [TCampo('PUS_LOGIN', 'VARCHAR(60) NOT NULL')]
    property Login: string read FLogin write FLogin;
    [TCampo('PUS_SENHA', 'VARCHAR(255) NOT NULL')]
    property Senha: string read FSenha write FSenha;
    [TCampo('PUS_ATIVO', 'SMALLINT DEFAULT 1 NOT NULL')]
    property Ativo: SmallInt read FAtivo write FAtivo;
    [TCampo('PUS_CRIADO_EM', 'TIMESTAMP')]
    property CriadoEm: TDateTime read FCriadoEm write FCriadoEm;
    [TCampo('PUS_ULTIMO_LOGIN_EM', 'TIMESTAMP')]
    property UltimoLoginEm: TDateTime read FUltimoLoginEm write FUltimoLoginEm;
  end;

implementation

end.
