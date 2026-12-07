unit JWT.Utils;

{
  Utilitarios JWT para geracao e validacao de tokens
  Usa biblioteca JOSE (delphi-jose-jwt) com timestamps explicitos em UTC
}

interface

uses
  System.SysUtils,
  System.JSON;

type
  TJWTUtils = class
  public
    /// <summary>Gera um token JWT com timestamps UTC e claims padrao</summary>
    class function GenerateToken(const AUserId: Integer; const ALogin: string): string;
    /// <summary>Gera um token JWT isolado para usuarios do Portal do Parceiro</summary>
    class function GeneratePartnerToken(const AParceiroUsuarioId, AParceriaId: Integer; const ALogin: string): string;
    /// <summary>Valida assinatura, expiracao UTC e claims e retorna clone das claims (caller deve liberar)</summary>
    class function ValidarECarregarClaims(const AToken: string): TJSONObject;
    /// <summary>Retorna o subject (login) de um token valido</summary>
    class function GetSubject(const AToken: string): string;
    /// <summary>Valida o token JWT e extrai os dados do usuario</summary>
    class function ValidarToken(const AToken: string; out AUserId: Integer; out ALogin: string): Boolean;
  end;

implementation

uses
  JOSE.Core.JWT,
  JOSE.Core.Builder,
  UnitConstants;

const
  JWT_CLOCK_SKEW_SECONDS = 30;

{ TJWTUtils }

class function TJWTUtils.GenerateToken(const AUserId: Integer; const ALogin: string): string;
var
  LJWT: TJWT;
  LNowUnix, LExpUnix: Int64;
begin
  LJWT := TJWT.Create;
  try
    LNowUnix := TConstants.AgoraUTCUnix;
    LExpUnix := LNowUnix + (Int64(TConstants.JWTExpirationMinutes) * 60);

    LJWT.Claims.Issuer   := TConstants.JWTIssuer;
    LJWT.Claims.Audience := TConstants.JWTAudience;
    LJWT.Claims.Subject  := ALogin;
    LJWT.Claims.JWTId    := TGUID.NewGuid.ToString;
    // Grava iat/exp diretamente em Unix Epoch UTC para independer do fuso do SO
    LJWT.Claims.JSON.AddPair('iat', TJSONNumber.Create(LNowUnix));
    LJWT.Claims.JSON.AddPair('exp', TJSONNumber.Create(LExpUnix));
    LJWT.Claims.JSON.AddPair('user_id', TJSONNumber.Create(AUserId));

    Result := TJOSE.SHA256CompactToken(TConstants.JWTSecret, LJWT);
  finally
    LJWT.Free;
  end;
end;

class function TJWTUtils.GeneratePartnerToken(const AParceiroUsuarioId, AParceriaId: Integer; const ALogin: string): string;
var
  LJWT: TJWT;
  LNowUnix, LExpUnix: Int64;
begin
  LJWT := TJWT.Create;
  try
    LNowUnix := TConstants.AgoraUTCUnix;
    LExpUnix := LNowUnix + (Int64(TConstants.JWTExpirationMinutes) * 60);

    LJWT.Claims.Issuer   := TConstants.JWTIssuer;
    LJWT.Claims.Audience := TConstants.JWTAudience;
    LJWT.Claims.Subject  := ALogin;
    LJWT.Claims.JWTId    := TGUID.NewGuid.ToString;
    LJWT.Claims.JSON.AddPair('iat', TJSONNumber.Create(LNowUnix));
    LJWT.Claims.JSON.AddPair('exp', TJSONNumber.Create(LExpUnix));
    LJWT.Claims.JSON.AddPair('scope', 'parceiro');
    LJWT.Claims.JSON.AddPair('parceiro_usuario_id', TJSONNumber.Create(AParceiroUsuarioId));
    LJWT.Claims.JSON.AddPair('parceria_id', TJSONNumber.Create(AParceriaId));

    Result := TJOSE.SHA256CompactToken(TConstants.JWTSecret, LJWT);
  finally
    LJWT.Free;
  end;
end;

class function TJWTUtils.ValidarECarregarClaims(const AToken: string): TJSONObject;
var
  LJWT: TJWT;
  LNowUnix, LExpUnix, LNbfUnix: Int64;
  LUserId: Integer;
  LParceiroUsuarioId: Integer;
  LParceriaId: Integer;
  LScope: string;
begin
  Result := nil;
  if Trim(AToken) = '' then
    Exit;

  try
    LJWT := TJOSE.Verify(TConstants.JWTSecret, AToken);
  except
    Exit(nil);
  end;

  if not Assigned(LJWT) then
    Exit;

  try
    if (not LJWT.Verified) or (not SameText(LJWT.Header.Algorithm, 'HS256')) then
      Exit;

    LNowUnix := TConstants.AgoraUTCUnix;

    if (not LJWT.Claims.JSON.TryGetValue<Int64>('exp', LExpUnix)) or (LExpUnix <= 0) then
      Exit;
    if LNowUnix > (LExpUnix + JWT_CLOCK_SKEW_SECONDS) then
      Exit;

    if LJWT.Claims.JSON.TryGetValue<Int64>('nbf', LNbfUnix) then
      if (LNowUnix + JWT_CLOCK_SKEW_SECONDS) < LNbfUnix then
        Exit;

    if LJWT.Claims.Issuer <> TConstants.JWTIssuer then
      Exit;

    if LJWT.Claims.Audience <> TConstants.JWTAudience then
      Exit;

    if Trim(LJWT.Claims.Subject) = '' then
      Exit;

    LScope := Trim(LJWT.Claims.JSON.GetValue<string>('scope', ''));
    if SameText(LScope, 'parceiro') then
    begin
      if (not LJWT.Claims.JSON.TryGetValue<Integer>('parceiro_usuario_id', LParceiroUsuarioId)) or (LParceiroUsuarioId <= 0) then
        Exit;
      if (not LJWT.Claims.JSON.TryGetValue<Integer>('parceria_id', LParceriaId)) or (LParceriaId <= 0) then
        Exit;
    end
    else
    begin
      if (not LJWT.Claims.JSON.TryGetValue<Integer>('user_id', LUserId)) or (LUserId <= 0) then
        Exit;
    end;

    Result := LJWT.Claims.JSON.Clone as TJSONObject;
  finally
    LJWT.Free;
  end;
end;

class function TJWTUtils.GetSubject(const AToken: string): string;
var
  LClaims: TJSONObject;
begin
  Result := '';
  LClaims := ValidarECarregarClaims(AToken);
  if Assigned(LClaims) then
  try
    Result := LClaims.GetValue<string>('sub', '');
  finally
    LClaims.Free;
  end;
end;

class function TJWTUtils.ValidarToken(const AToken: string; out AUserId: Integer; out ALogin: string): Boolean;
var
  LClaims: TJSONObject;
begin
  Result := False;
  AUserId := 0;
  ALogin := '';

  LClaims := ValidarECarregarClaims(AToken);
  if Assigned(LClaims) then
  try
    ALogin := LClaims.GetValue<string>('sub', '');
    if LClaims.TryGetValue<Integer>('user_id', AUserId) then
      Result := (AUserId > 0) and (ALogin <> '');
  finally
    LClaims.Free;
  end;
end;

end.
