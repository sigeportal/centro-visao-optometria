unit UnitCapturaFotoSessao.Model;

interface

uses
  System.SysUtils,
  UnitPortalORM.Model,
  UnitTabelaBase.Model;

type
  [TNomeTabela('CAPTURA_FOTO_SESSAO', 'CFS_ID')]
  TModelCapturaFotoSessao = class(TTabelaBase)
  private
    FId: Integer;
    FTokenHash: string;
    FStatus: string;
    FCriadoPor: Integer;
    FMimeType: string;
    FFotoBase64: string;
    FIpEnvio: string;
    FCriadoEm: TDateTime;
    FExpiraEm: TDateTime;
    FRecebidaEm: TDateTime;
  public
    [TCampo('CFS_ID', 'INTEGER NOT NULL PRIMARY KEY')]
    property Id: Integer read FId write FId;

    [TCampo('CFS_TOKEN_HASH', 'VARCHAR(64) NOT NULL')]
    property TokenHash: string read FTokenHash write FTokenHash;

    [TCampo('CFS_STATUS', 'VARCHAR(20) NOT NULL')]
    property Status: string read FStatus write FStatus;

    [TCampo('CFS_CRIADO_POR', 'INTEGER NOT NULL')]
    property CriadoPor: Integer read FCriadoPor write FCriadoPor;

    [TCampo('CFS_MIME_TYPE', 'VARCHAR(30)')]
    property MimeType: string read FMimeType write FMimeType;

    [TCampo('CFS_FOTO_BASE64', 'BLOB SUB_TYPE 1')]
    property FotoBase64: string read FFotoBase64 write FFotoBase64;

    [TCampo('CFS_IP_ENVIO', 'VARCHAR(64)')]
    property IpEnvio: string read FIpEnvio write FIpEnvio;

    [TCampo('CFS_CRIADO_EM', 'TIMESTAMP NOT NULL')]
    property CriadoEm: TDateTime read FCriadoEm write FCriadoEm;

    [TCampo('CFS_EXPIRA_EM', 'TIMESTAMP NOT NULL')]
    property ExpiraEm: TDateTime read FExpiraEm write FExpiraEm;

    [TCampo('CFS_RECEBIDA_EM', 'TIMESTAMP')]
    property RecebidaEm: TDateTime read FRecebidaEm write FRecebidaEm;
  end;

implementation

end.
