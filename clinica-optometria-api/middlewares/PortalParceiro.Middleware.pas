unit PortalParceiro.Middleware;

interface

uses
  Horse,
  Horse.Callback;

const
  PORTAL_PERM_EDITAR = 'pode_editar';
  PORTAL_PERM_CANCELAR = 'pode_cancelar';
  PORTAL_PERM_VER_AGENDAMENTOS = 'ver_agendamentos';
  PORTAL_PERM_VER_RELATORIOS = 'ver_relatorios';

function ParceiroUsuarioIdAutenticado(Req: THorseRequest): Integer;
function ParceriaIdAutenticada(Req: THorseRequest): Integer;
function AutorizarPortalParceiro(const APermissao: string;
  const ACallback: THorseCallback): THorseCallback;

implementation

uses
  Data.DB,
  System.JSON,
  System.SysUtils,
  Horse.Commons,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  Correlation.Middleware,
  Response.Utils,
  Logger.Utils;

function ClaimsDoPortal(Req: THorseRequest): TJSONObject;
begin
  Result := Req.Session<TJSONObject>;
end;

function ParceiroUsuarioIdAutenticado(Req: THorseRequest): Integer;
var
  LClaims: TJSONObject;
begin
  Result := 0;
  LClaims := ClaimsDoPortal(Req);
  if Assigned(LClaims) and SameText(Trim(LClaims.GetValue<string>('scope', '')), 'parceiro') then
    Result := LClaims.GetValue<Integer>('parceiro_usuario_id', 0);
end;

function ParceriaIdAutenticada(Req: THorseRequest): Integer;
var
  LClaims: TJSONObject;
begin
  Result := 0;
  LClaims := ClaimsDoPortal(Req);
  if Assigned(LClaims) and SameText(Trim(LClaims.GetValue<string>('scope', '')), 'parceiro') then
    Result := LClaims.GetValue<Integer>('parceria_id', 0);
end;

function PermissaoPortalAtiva(ADataSet: TDataSet; const APermissao: string): Boolean;
begin
  if Trim(APermissao) = '' then
    Exit(True);
  if SameText(APermissao, PORTAL_PERM_EDITAR) then
    Exit(ADataSet.FieldByName('PCO_PODE_EDITAR').AsInteger = 1);
  if SameText(APermissao, PORTAL_PERM_CANCELAR) then
    Exit(ADataSet.FieldByName('PCO_PODE_CANCELAR').AsInteger = 1);
  if SameText(APermissao, PORTAL_PERM_VER_AGENDAMENTOS) then
    Exit(ADataSet.FieldByName('PCO_VER_AGENDAMENTOS').AsInteger = 1);
  if SameText(APermissao, PORTAL_PERM_VER_RELATORIOS) then
    Exit(ADataSet.FieldByName('PCO_VER_RELATORIOS').AsInteger = 1);
  Result := False;
end;

function AutorizarPortalParceiro(const APermissao: string;
  const ACallback: THorseCallback): THorseCallback;
begin
  Result :=
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    var
      LUsuarioId: Integer;
      LParceriaId: Integer;
      LQuery: iQuery;
      LCorrelationId: string;
    begin
      try
        LUsuarioId := ParceiroUsuarioIdAutenticado(Req);
        LParceriaId := ParceriaIdAutenticada(Req);
        if (LUsuarioId <= 0) or (LParceriaId <= 0) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso restrito ao Portal do Parceiro', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        LQuery := TDatabase.Query;
        LQuery.Clear;
        LQuery.Add('SELECT FIRST 1 PU.PUS_ATIVO, P.PAR_ATIVO, ');
        LQuery.Add('COALESCE(PC.PCO_PORTAL_ATIVO, 0) AS PCO_PORTAL_ATIVO, ');
        LQuery.Add('COALESCE(PC.PCO_PODE_EDITAR, 0) AS PCO_PODE_EDITAR, ');
        LQuery.Add('COALESCE(PC.PCO_PODE_CANCELAR, 0) AS PCO_PODE_CANCELAR, ');
        LQuery.Add('COALESCE(PC.PCO_VER_AGENDAMENTOS, 0) AS PCO_VER_AGENDAMENTOS, ');
        LQuery.Add('COALESCE(PC.PCO_VER_RELATORIOS, 0) AS PCO_VER_RELATORIOS ');
        LQuery.Add('FROM PARCERIA_USUARIOS PU ');
        LQuery.Add('JOIN PARCERIAS P ON P.PAR_ID = PU.PUS_PARCERIA_ID ');
        LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = P.PAR_ID ');
        LQuery.Add('WHERE PU.PUS_ID = :USUARIO_ID AND PU.PUS_PARCERIA_ID = :PARCERIA_ID');
        LQuery.AddParam('USUARIO_ID', LUsuarioId);
        LQuery.AddParam('PARCERIA_ID', LParceriaId);
        LQuery.Open;

        if LQuery.DataSet.IsEmpty or
           (LQuery.DataSet.FieldByName('PUS_ATIVO').AsInteger <> 1) or
           (LQuery.DataSet.FieldByName('PAR_ATIVO').AsInteger <> 1) or
           (LQuery.DataSet.FieldByName('PCO_PORTAL_ATIVO').AsInteger <> 1) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso ao portal inativo ou revogado', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        if not PermissaoPortalAtiva(LQuery.DataSet, APermissao) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Permissao nao habilitada para este parceiro', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        ACallback(Req, Res, Next);
      except
        on E: Exception do
        begin
          LCorrelationId := ObterCorrelationId(Req);
          TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PortalParceiroMiddleware']), E);
          Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
            .Status(THTTPStatus.InternalServerError);
        end;
      end;
    end;
end;

end.
