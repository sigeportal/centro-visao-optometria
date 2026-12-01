unit CapturaFoto.Controller;

interface

uses
  Horse;

type
  TCapturaFotoController = class
  public
    class procedure Registrar;
    class function VerificarRateLimit(const AChave: string; AMaxRequisicoes, AJanelaSegundos: Integer): Boolean;
    class procedure LimparRateLimit;
    class procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Consultar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Cancelar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ValidarPublico(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ReceberFotoPublica(Req: THorseRequest; Res: THorseResponse; Next: TProc);
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.JSON,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  Horse.Commons,
  Horse.Utils.ClientIP,
  Autorizacao.Middleware,
  Autorizacao.Service,
  CapturaFoto.Service,
  Correlation.Middleware,
  Logger.Utils,
  Response.Utils;

type
  TRateLimitEntry = record
    InicioJanela: TDateTime;
    Contagem: Integer;
  end;

const
  MAX_RAW_BODY_BYTES = 3 * 1024 * 1024;
  RATE_LIMIT_JANELA_SEGUNDOS = 60;
  RATE_LIMIT_MAX_IP = 20;
  RATE_LIMIT_MAX_TOKEN = 10;
  RATE_LIMIT_MAX_ENTRIES = 512;

var
  GRateLock: TCriticalSection;
  GRateEntries: TDictionary<string, TRateLimitEntry>;

function ObterIpCliente(Req: THorseRequest): string;
begin
  Result := Trim(ClientIP(Req));
  if Result = '' then
    Result := Trim(Req.RawWebRequest.RemoteAddr);
  if Result = '' then
    Result := 'desconhecido';
end;

function ObterLoginAutenticado(Req: THorseRequest): string;
var
  LClaims: TJSONObject;
begin
  Result := '';
  LClaims := Req.Session<TJSONObject>;
  if Assigned(LClaims) then
    Result := LClaims.GetValue<string>('sub', '');
end;

function ExcedeuRateLimitPublico(const AIp, AToken: string; Res: THorseResponse): Boolean;
var
  LPrefixoToken: string;
begin
  Result := not TCapturaFotoController.VerificarRateLimit('ip:' + AIp, RATE_LIMIT_MAX_IP, RATE_LIMIT_JANELA_SEGUNDOS);
  if not Result then
  begin
    LPrefixoToken := Copy(LowerCase(Trim(AToken)), 1, 16);
    if LPrefixoToken <> '' then
      Result := not TCapturaFotoController.VerificarRateLimit('tok:' + LPrefixoToken, RATE_LIMIT_MAX_TOKEN, RATE_LIMIT_JANELA_SEGUNDOS);
  end;

  if Result then
  begin
    Res.RawWebResponse.SetCustomHeader('Retry-After', IntToStr(RATE_LIMIT_JANELA_SEGUNDOS));
    Res.Send<TJSONObject>(TResponseUtils.Error(
      'Muitas tentativas. Aguarde alguns segundos e tente novamente.',
      429
    )).Status(THTTPStatus.TooManyRequests);
  end;
end;

procedure ResponderExcecao(Req: THorseRequest; Res: THorseResponse;
  E: Exception; const AContexto: string);
var
  LCorrelationId: string;
begin
  if E is ECapturaFotoValidacao then
    Res.Send<TJSONObject>(TResponseUtils.BadRequest(E.Message))
      .Status(THTTPStatus.BadRequest)
  else if E is ECapturaFotoNaoEncontrada then
    Res.Send<TJSONObject>(TResponseUtils.NotFound(E.Message))
      .Status(THTTPStatus.NotFound)
  else if E is ECapturaFotoProibida then
    Res.Send<TJSONObject>(TResponseUtils.Forbidden(E.Message))
      .Status(THTTPStatus.Forbidden)
  else if E is ECapturaFotoExpirada then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 410))
      .Status(THTTPStatus.Gone)
  else if E is ECapturaFotoPayloadGrande then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 413))
      .Status(THTTPStatus.PayloadTooLarge)
  else
  begin
    LCorrelationId := ObterCorrelationId(Req);
    TLogger.Error(Format('[%s] %s', [LCorrelationId, AContexto]), E);
    Res.Send<TJSONObject>(TResponseUtils.InternalError(
      'Ocorreu um erro interno ao processar a solicitacao',
      LCorrelationId
    )).Status(THTTPStatus.InternalServerError);
  end;
end;

{ TCapturaFotoController }

class procedure TCapturaFotoController.Registrar;
begin
  THorse.Group.Prefix('/v1/capturas-foto').Post('', AutorizarRota(PERM_PACIENTE_ALTERAR, Criar));
  THorse.Group.Prefix('/v1/capturas-foto').Get('/:id', AutorizarRota(PERM_PACIENTE_ALTERAR, Consultar));
  THorse.Group.Prefix('/v1/capturas-foto').Delete('/:id', AutorizarRota(PERM_PACIENTE_ALTERAR, Cancelar));

  THorse.Group.Prefix('/v1/captura-foto').Get('/:token', ValidarPublico);
  THorse.Group.Prefix('/v1/captura-foto').Post('/:token', ReceberFotoPublica);
end;

class function TCapturaFotoController.VerificarRateLimit(const AChave: string;
  AMaxRequisicoes, AJanelaSegundos: Integer): Boolean;
var
  LAgora: TDateTime;
  LEntry: TRateLimitEntry;
  LKeysToRemove: TList<string>;
  LPair: TPair<string, TRateLimitEntry>;
  LKey: string;
begin
  if (AMaxRequisicoes <= 0) or (AJanelaSegundos <= 0) then
    Exit(False);

  // shortcut: in-memory per-instance rate limit; move counters to Firebird/Redis if multi-instance Cloud Run abuse occurs
  GRateLock.Enter;
  try
    LAgora := Now;

    if GRateEntries.Count > RATE_LIMIT_MAX_ENTRIES then
    begin
      LKeysToRemove := TList<string>.Create;
      try
        for LPair in GRateEntries do
        begin
          if SecondsBetween(LAgora, LPair.Value.InicioJanela) >= AJanelaSegundos then
            LKeysToRemove.Add(LPair.Key);
        end;
        for LKey in LKeysToRemove do
          GRateEntries.Remove(LKey);
      finally
        LKeysToRemove.Free;
      end;
    end;

    if GRateEntries.TryGetValue(AChave, LEntry) and
       (SecondsBetween(LAgora, LEntry.InicioJanela) < AJanelaSegundos) then
    begin
      if LEntry.Contagem >= AMaxRequisicoes then
        Exit(False);
      Inc(LEntry.Contagem);
      GRateEntries.AddOrSetValue(AChave, LEntry);
      Exit(True);
    end;

    LEntry.InicioJanela := LAgora;
    LEntry.Contagem := 1;
    GRateEntries.AddOrSetValue(AChave, LEntry);
    Result := True;
  finally
    GRateLock.Leave;
  end;
end;

class procedure TCapturaFotoController.LimparRateLimit;
begin
  GRateLock.Enter;
  try
    GRateEntries.Clear;
  finally
    GRateLock.Leave;
  end;
end;

class procedure TCapturaFotoController.Criar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LService: TCapturaFotoService;
  LData: TJSONObject;
begin
  LService := TCapturaFotoService.Create;
  try
    try
      LData := LService.CriarSessao(
        UsuarioIdAutenticado(Req),
        ObterLoginAutenticado(Req),
        ObterIpCliente(Req),
        ObterCorrelationId(Req)
      );
      Res.Send<TJSONObject>(TResponseUtils.Success('Sessao de captura criada', LData))
        .Status(THTTPStatus.Created);
    except
      on E: Exception do
        ResponderExcecao(Req, Res, E, 'CapturaFotoController.Criar');
    end;
  finally
    LService.Free;
  end;
end;

class procedure TCapturaFotoController.Consultar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LService: TCapturaFotoService;
  LId: Integer;
  LData: TJSONObject;
begin
  LId := StrToIntDef(Req.Params['id'], 0);
  if LId <= 0 then
  begin
    Res.Send<TJSONObject>(TResponseUtils.BadRequest('Identificador de sessao invalido'))
      .Status(THTTPStatus.BadRequest);
    Exit;
  end;

  LService := TCapturaFotoService.Create;
  try
    try
      LData := LService.ConsultarSessao(
        LId,
        UsuarioIdAutenticado(Req),
        ObterLoginAutenticado(Req),
        ObterIpCliente(Req),
        ObterCorrelationId(Req)
      );
      Res.Send<TJSONObject>(TResponseUtils.Success('Status da sessao de captura', LData))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
        ResponderExcecao(Req, Res, E, 'CapturaFotoController.Consultar');
    end;
  finally
    LService.Free;
  end;
end;

class procedure TCapturaFotoController.Cancelar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LService: TCapturaFotoService;
  LId: Integer;
begin
  LId := StrToIntDef(Req.Params['id'], 0);
  if LId <= 0 then
  begin
    Res.Send<TJSONObject>(TResponseUtils.BadRequest('Identificador de sessao invalido'))
      .Status(THTTPStatus.BadRequest);
    Exit;
  end;

  LService := TCapturaFotoService.Create;
  try
    try
      LService.CancelarSessao(
        LId,
        UsuarioIdAutenticado(Req),
        ObterLoginAutenticado(Req),
        ObterIpCliente(Req),
        ObterCorrelationId(Req)
      );
      Res.Send<TJSONObject>(TResponseUtils.Success('Sessao de captura cancelada'))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
        ResponderExcecao(Req, Res, E, 'CapturaFotoController.Cancelar');
    end;
  finally
    LService.Free;
  end;
end;

class procedure TCapturaFotoController.ValidarPublico(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LToken: string;
  LIp: string;
  LService: TCapturaFotoService;
  LData: TJSONObject;
begin
  LToken := Trim(Req.Params['token']);
  LIp := ObterIpCliente(Req);
  if ExcedeuRateLimitPublico(LIp, LToken, Res) then
    Exit;

  LService := TCapturaFotoService.Create;
  try
    try
      LData := LService.ValidarTokenPublico(LToken);
      Res.Send<TJSONObject>(TResponseUtils.Success('Sessao valida', LData))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
        ResponderExcecao(Req, Res, E, 'CapturaFotoController.ValidarPublico');
    end;
  finally
    LService.Free;
  end;
end;

class procedure TCapturaFotoController.ReceberFotoPublica(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LToken: string;
  LIp: string;
  LBody: TJSONObject;
  LFoto: string;
  LService: TCapturaFotoService;
  LData: TJSONObject;
begin
  LToken := Trim(Req.Params['token']);
  LIp := ObterIpCliente(Req);
  if ExcedeuRateLimitPublico(LIp, LToken, Res) then
    Exit;

  if (Req.RawWebRequest.ContentLength > MAX_RAW_BODY_BYTES) or
     (Int64(Length(Req.Body)) > MAX_RAW_BODY_BYTES) then
  begin
    Res.Send<TJSONObject>(TResponseUtils.Error(
      'Imagem excede o limite maximo permitido (2 MB)',
      413
    )).Status(THTTPStatus.PayloadTooLarge);
    Exit;
  end;

  LBody := TResponseUtils.BodyAsJSONObject(Req);
  if not Assigned(LBody) then
  begin
    Res.Send<TJSONObject>(TResponseUtils.BadRequest('Payload JSON invalido'))
      .Status(THTTPStatus.BadRequest);
    Exit;
  end;

  LFoto := LBody.GetValue<string>('foto', '');
  if Trim(LFoto) = '' then
    LFoto := LBody.GetValue<string>('foto_base64', '');

  LService := TCapturaFotoService.Create;
  try
    try
      LData := LService.ReceberFotoPublica(
        LToken,
        LFoto,
        LIp,
        ObterCorrelationId(Req)
      );
      Res.Send<TJSONObject>(TResponseUtils.Success('Foto enviada com sucesso!', LData))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
        ResponderExcecao(Req, Res, E, 'CapturaFotoController.ReceberFotoPublica');
    end;
  finally
    LService.Free;
  end;
end;

initialization
  GRateLock := TCriticalSection.Create;
  GRateEntries := TDictionary<string, TRateLimitEntry>.Create;

finalization
  FreeAndNil(GRateEntries);
  FreeAndNil(GRateLock);

end.
