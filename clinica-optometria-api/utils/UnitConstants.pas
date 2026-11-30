unit UnitConstants;

interface

uses
  System.SysUtils;

type
  EConfiguracaoInvalida = class(Exception);

  TAPIError = class
  private
    Ferror: string;
  public
    property error: string read Ferror write Ferror;
  end;

  TConstants = class
  public
    class function DBHost: string;
    class function DBPort: Integer;
    class function DBName: string;
    class function DBUser: string;
    class function DBPass: string;
    class function FBVendorLib: string;
    class function BancoDados: string;
    class function JWTSecret: string;
    class function JWTExpirationMinutes: Integer;
    class function JWTIssuer: string;
    class function JWTAudience: string;
    class function CORSAllowedOrigins: string;
    class function EnableSwagger: Boolean;
    class function StoragePath: string;
    class function TimezoneOffsetHours: Integer;
    class function AgoraClinica: TDateTime;
    class function HojeClinica: TDate;
    class function AgoraUTCUnix: Int64;
    class procedure ValidarConfiguracaoObrigatoria;
    class procedure CarregarArquivoEnv(const ACaminho: string = '');
  end;

const
  // Timezone
  TIMEZONE_OFFSET = -4; // Cuiaba UTC-4
  JWT_DEFAULT_EXPIRATION_MINUTES = 60;
  JWT_DEFAULT_ISSUER = 'centrovisao-api';
  JWT_DEFAULT_AUDIENCE = 'centrovisao-app';
  CORS_DEFAULT_ORIGINS = 'http://localhost:5173,http://127.0.0.1:5173,http://localhost:3000,http://127.0.0.1:3000';

implementation

{ TConstants }

uses
  System.StrUtils,
  System.Classes,
  System.DateUtils,
  System.IOUtils,
  System.Hash
  {$IFDEF MSWINDOWS}
  ,Winapi.Windows
  {$ENDIF}
  {$IFDEF POSIX}
  ,Posix.Stdlib
  {$ENDIF}
  ;

class procedure TConstants.CarregarArquivoEnv(const ACaminho: string);
var
  LArquivo: string;
  LLinhas: TStringList;
  LLinha, LChave, LValor: string;
  LPos, I: Integer;
begin
  if not ACaminho.IsEmpty then
    LArquivo := ACaminho
  else if FileExists('.env') then
    LArquivo := '.env'
  else if FileExists(TPath.Combine(ExtractFilePath(ParamStr(0)), '.env')) then
    LArquivo := TPath.Combine(ExtractFilePath(ParamStr(0)), '.env')
  else if FileExists(TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), '..'), '.env')) then
    LArquivo := TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), '..'), '.env')
  else if FileExists(TPath.Combine('clinica-optometria-api', '.env')) then
    LArquivo := TPath.Combine('clinica-optometria-api', '.env');

  if (not LArquivo.IsEmpty) and FileExists(LArquivo) then
  begin
    LLinhas := TStringList.Create;
    try
      LLinhas.LoadFromFile(LArquivo);
      for I := 0 to LLinhas.Count - 1 do
      begin
        LLinha := Trim(LLinhas[I]);
        if LLinha.IsEmpty or LLinha.StartsWith('#') then
          Continue;
        LPos := Pos('=', LLinha);
        if LPos > 1 then
        begin
          LChave := Trim(Copy(LLinha, 1, LPos - 1));
          LValor := Trim(Copy(LLinha, LPos + 1, MaxInt));
          {$IFDEF MSWINDOWS}
          SetEnvironmentVariable(PChar(LChave), PChar(LValor));
          {$ENDIF}
          {$IFDEF POSIX}
          setenv(MarshaledAString(UTF8Encode(LChave)), MarshaledAString(UTF8Encode(LValor)), 1);
          {$ENDIF}
        end;
      end;
    finally
      LLinhas.Free;
    end;
  end;
end;

class function TConstants.DBHost: string;
begin
  Result := Trim(GetEnvironmentVariable('DB_HOST'));
end;

class function TConstants.DBPort: Integer;
begin
  Result := StrToIntDef(Trim(GetEnvironmentVariable('DB_PORT')), 3050);
  if Result <= 0 then
    Result := 3050;
end;

class function TConstants.DBName: string;
begin
  Result := Trim(GetEnvironmentVariable('DB_NAME'));
  if Result.IsEmpty then
    Result := Trim(GetEnvironmentVariable('CAMINHO_BD'));
end;

class function TConstants.DBUser: string;
begin
  Result := Trim(GetEnvironmentVariable('DB_USER'));
  if Result.IsEmpty then
    Result := 'SYSDBA';
end;

class function TConstants.DBPass: string;
begin
  Result := GetEnvironmentVariable('DB_PASS');
  if Result.IsEmpty then
    Result := 'masterkey';
end;

class function TConstants.FBVendorLib: string;
begin
  Result := Trim(GetEnvironmentVariable('FB_VENDOR_LIB'));
end;

class function TConstants.BancoDados: string;
begin
  Result := DBName;
end;

class function TConstants.StoragePath: string;
var
  LEnv: string;
begin
  LEnv := Trim(GetEnvironmentVariable('STORAGE_PATH'));
  if not LEnv.IsEmpty then
    Result := LEnv
  else
    Result := TPath.Combine(TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), '..'), 'DADOS'), 'uploads');
end;

class function TConstants.JWTSecret: string;
begin
  Result := Trim(GetEnvironmentVariable('JWT_SECRET'));
end;

class function TConstants.JWTExpirationMinutes: Integer;
var
  LEnv: string;
begin
  LEnv := GetEnvironmentVariable('JWT_EXPIRATION_MINUTES');
  Result := StrToIntDef(LEnv, JWT_DEFAULT_EXPIRATION_MINUTES);
  if Result <= 0 then
    Result := JWT_DEFAULT_EXPIRATION_MINUTES;
end;

class function TConstants.JWTIssuer: string;
var
  LEnv: string;
begin
  LEnv := GetEnvironmentVariable('JWT_ISSUER');
  if LEnv.IsEmpty then
    Result := JWT_DEFAULT_ISSUER
  else
    Result := LEnv;
end;

class function TConstants.JWTAudience: string;
var
  LEnv: string;
begin
  LEnv := GetEnvironmentVariable('JWT_AUDIENCE');
  if LEnv.IsEmpty then
    Result := JWT_DEFAULT_AUDIENCE
  else
    Result := LEnv;
end;

class function TConstants.CORSAllowedOrigins: string;
var
  LEnv: string;
begin
  LEnv := GetEnvironmentVariable('CORS_ALLOWED_ORIGINS');
  if LEnv.IsEmpty then
    Result := CORS_DEFAULT_ORIGINS
  else
    Result := LEnv;
end;

class function TConstants.EnableSwagger: Boolean;
var
  LEnv: string;
begin
  LEnv := Trim(GetEnvironmentVariable('ENABLE_SWAGGER'));
  Result := SameText(LEnv, 'true') or (LEnv = '1');
end;

class function TConstants.TimezoneOffsetHours: Integer;
var
  LEnv: string;
begin
  LEnv := Trim(GetEnvironmentVariable('APP_TIMEZONE_OFFSET'));
  if LEnv.IsEmpty then
    Result := TIMEZONE_OFFSET
  else
  begin
    Result := StrToIntDef(LEnv, TIMEZONE_OFFSET);
    if (Result < -12) or (Result > 14) then
      Result := TIMEZONE_OFFSET;
  end;
end;

class function TConstants.AgoraClinica: TDateTime;
begin
  Result := IncHour(TTimeZone.Local.ToUniversalTime(Now), TimezoneOffsetHours);
end;

class function TConstants.HojeClinica: TDate;
begin
  Result := DateOf(AgoraClinica);
end;

class function TConstants.AgoraUTCUnix: Int64;
begin
  Result := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(Now), True);
end;

class procedure TConstants.ValidarConfiguracaoObrigatoria;
const
  LEGACY_SECRET_SHA256 = '7efb49d4ed0bc2ce8c21d0937fcce8c4e74302f2ad5f8a31875da402fd3ffa3b';
var
  LSecret, LSecretUpper, LSecretHash: string;
begin
  CarregarArquivoEnv;
  LSecret := JWTSecret;
  if LSecret.IsEmpty then
    raise EConfiguracaoInvalida.Create('A variavel de ambiente JWT_SECRET nao esta definida.');

  if Length(LSecret) < 32 then
    raise EConfiguracaoInvalida.Create('A variavel de ambiente JWT_SECRET deve ter no minimo 32 caracteres.');

  LSecretUpper := UpperCase(LSecret);
  LSecretHash := THashSHA2.GetHashString(LSecret, THashSHA2.TSHA2Version.SHA256);
  if SameText(LSecretHash, LEGACY_SECRET_SHA256) or
     (Pos('EXEMPLO', LSecretUpper) > 0) or
     (Pos('TROQUE', LSecretUpper) > 0) or
     (Pos('CHANGE', LSecretUpper) > 0) or
     (Pos('DEFAULT', LSecretUpper) > 0) then
    raise EConfiguracaoInvalida.Create('A variavel de ambiente JWT_SECRET utiliza um valor fraco ou de exemplo.');

  if Trim(CORSAllowedOrigins) = '*' then
    raise EConfiguracaoInvalida.Create('CORS_ALLOWED_ORIGINS nao pode ser curinga (*).');

  if DBName.IsEmpty then
    raise EConfiguracaoInvalida.Create('A variavel de ambiente DB_NAME ou CAMINHO_BD nao esta definida.');
end;

end.
