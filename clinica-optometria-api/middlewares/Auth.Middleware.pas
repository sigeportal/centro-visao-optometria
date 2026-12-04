unit Auth.Middleware;

interface

uses
  Horse,
  System.SysUtils,
  System.StrUtils,
  System.JSON;

function RotaCapturaFotoPublica(const AMethod, APath: string): Boolean;
procedure MiddlewareAuth(Req: THorseRequest; Res: THorseResponse; Next: TNextProc);

implementation

uses
  Horse.Commons,
  UnitConstants,
  JWT.Utils,
  Response.Utils;

function ExtrairBearerToken(Req: THorseRequest): string;
var
  LHeader: string;
begin
  Result := '';
  LHeader := Trim(Req.Headers['Authorization']);
  if LHeader = '' then
    LHeader := Trim(Req.Headers['authorization']);

  if StartsText('Bearer ', LHeader) then
    Result := Trim(Copy(LHeader, 8, MaxInt));
end;

function RotaCapturaFotoPublica(const AMethod, APath: string): Boolean;
const
  PREFIXO_CAPTURA_PUBLICA = '/v1/captura-foto/';
begin
  Result :=
    (SameText(AMethod, 'GET') or SameText(AMethod, 'POST')) and
    APath.StartsWith(PREFIXO_CAPTURA_PUBLICA) and
    (Length(APath) > Length(PREFIXO_CAPTURA_PUBLICA));
end;

procedure MiddlewareAuth(Req: THorseRequest; Res: THorseResponse; Next: TNextProc);
var
  LPath: string;
  LToken: string;
  LClaims: TJSONObject;
begin
  LPath := Req.RawWebRequest.PathInfo;
  if (TConstants.EnableSwagger and LPath.StartsWith('/swagger')) or
     LPath.StartsWith('/v1/auth/login') or
     LPath.StartsWith('/v1/portal-parceiro/auth/login') or
     LPath.StartsWith('/health') or
     RotaCapturaFotoPublica(Req.RawWebRequest.Method, LPath) or
     (SameText(Req.RawWebRequest.Method, 'GET') and
       (LPath.StartsWith('/v1/usuarios/') or LPath.StartsWith('/v1/auth/usuarios/') or LPath.StartsWith('/v1/pacientes/')) and
       LPath.EndsWith('/foto')) then
  begin
    Next;
    Exit;
  end;

  LToken := ExtrairBearerToken(Req);
  LClaims := TJWTUtils.ValidarECarregarClaims(LToken);
  if not Assigned(LClaims) then
  begin
    Res.Send<TJSONObject>(TResponseUtils.Unauthorized('Token invalido ou expirado'))
      .Status(THTTPStatus.Unauthorized);
    Exit;
  end;

  Req.Session(LClaims);
  try
    Next;
  finally
    LClaims.Free;
  end;
end;

end.
