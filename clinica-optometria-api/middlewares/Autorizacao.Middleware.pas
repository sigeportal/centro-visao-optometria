unit Autorizacao.Middleware;

interface

uses
  Horse,
  Horse.Callback;

function UsuarioIdAutenticado(Req: THorseRequest): Integer;
function ExigirPermissao(const APermissao: string): THorseCallback;
function AutorizarRota(const APermissao: string;
  const ACallback: THorseCallback): THorseCallback;

implementation

uses
  System.JSON,
  System.SysUtils,
  Horse.Commons,
  Autorizacao.Service,
  Correlation.Middleware,
  Response.Utils,
  Logger.Utils;

function EscopoParceiro(Req: THorseRequest): Boolean;
var
  LClaims: TJSONObject;
begin
  Result := False;
  LClaims := Req.Session<TJSONObject>;
  if Assigned(LClaims) then
    Result := SameText(Trim(LClaims.GetValue<string>('scope', '')), 'parceiro');
end;

function UsuarioIdAutenticado(Req: THorseRequest): Integer;
var
  LClaims: TJSONObject;
begin
  Result := 0;
  LClaims := Req.Session<TJSONObject>;
  if Assigned(LClaims) and (not SameText(Trim(LClaims.GetValue<string>('scope', '')), 'parceiro')) then
    Result := LClaims.GetValue<Integer>('user_id', 0);
end;

function ExigirPermissao(const APermissao: string): THorseCallback;
begin
  Result :=
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    var
      LUsuarioId: Integer;
      LCorrelationId: string;
    begin
      try
        if EscopoParceiro(Req) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso negado para este escopo', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        LUsuarioId := UsuarioIdAutenticado(Req);
        if LUsuarioId <= 0 then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Unauthorized('Usuario nao autenticado'))
            .Status(THTTPStatus.Unauthorized);
          Exit;
        end;

        if not TAutorizacaoService.TemPermissao(LUsuarioId, APermissao) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso negado para esta operacao', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        Next;
      except
        on E: Exception do
        begin
          LCorrelationId := ObterCorrelationId(Req);
          TLogger.Error(Format('[%s] %s', [LCorrelationId, 'AutorizacaoMiddleware.ExigirPermissao']), E);
          Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
            .Status(THTTPStatus.InternalServerError);
        end;
      end;
    end;
end;

function AutorizarRota(const APermissao: string;
  const ACallback: THorseCallback): THorseCallback;
begin
  Result :=
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    var
      LUsuarioId: Integer;
      LCorrelationId: string;
    begin
      try
        if EscopoParceiro(Req) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso negado para este escopo', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        LUsuarioId := UsuarioIdAutenticado(Req);
        if LUsuarioId <= 0 then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Unauthorized('Usuario nao autenticado'))
            .Status(THTTPStatus.Unauthorized);
          Exit;
        end;

        if not TAutorizacaoService.TemPermissao(LUsuarioId, APermissao) then
        begin
          Res.Send<TJSONObject>(TResponseUtils.Error('Acesso negado para esta operacao', 403))
            .Status(THTTPStatus.Forbidden);
          Exit;
        end;

        ACallback(Req, Res, Next);
      except
        on E: Exception do
        begin
          LCorrelationId := ObterCorrelationId(Req);
          TLogger.Error(Format('[%s] %s', [LCorrelationId, 'AutorizacaoMiddleware.AutorizarRota']), E);
          Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
            .Status(THTTPStatus.InternalServerError);
        end;
      end;
    end;
end;

end.
