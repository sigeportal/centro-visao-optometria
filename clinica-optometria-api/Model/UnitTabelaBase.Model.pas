unit UnitTabelaBase.Model;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  UnitConnection.Model.Interfaces,
  UnitPortalORM.Model;

type
  TTabelaBase = class(TTabela)
  public
    constructor Create(BancoDeDados: TFDConnection; TransacaoExterna: TFDTransaction = nil); overload;
    constructor Create(BancoDeDados: iConnection); overload;
    constructor Create; overload;
    destructor Destroy; override;
  end;

implementation

{ TTabelaBase }

constructor TTabelaBase.Create(BancoDeDados: TFDConnection; TransacaoExterna: TFDTransaction);
begin
  inherited Create(BancoDeDados, TransacaoExterna);
end;

constructor TTabelaBase.Create(BancoDeDados: iConnection);
begin
  inherited Create(BancoDeDados);
  // PortalORM.TTabela.Create(iConnection) nao guarda FBancoDeDados; atribuir aqui evita vazamento de conexao no Destroy
  FBancoDeDados := BancoDeDados;
end;

constructor TTabelaBase.Create;
begin
  inherited Create;
end;

destructor TTabelaBase.Destroy;
begin
  if Assigned(IBQRBusca) then
    IBQRBusca.DisposeOf;
  if Assigned(TransacaoBusca) then
    TransacaoBusca.DisposeOf;
  inherited Destroy;
end;

end.
