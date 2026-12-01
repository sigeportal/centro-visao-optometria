unit CapturaFoto.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  ECapturaFotoValidacao = class(Exception);
  ECapturaFotoNaoEncontrada = class(Exception);
  ECapturaFotoProibida = class(Exception);
  ECapturaFotoExpirada = class(Exception);
  ECapturaFotoPayloadGrande = class(Exception);

  TCapturaFotoService = class
  public
    const
      TTL_MINUTOS = 5;
      TOKEN_BYTES = 32;
      MAX_FOTO_CAPTURA_BYTES = 2 * 1024 * 1024;
      RETENCAO_LIMPEZA_MINUTOS = 60;
      STATUS_AGUARDANDO = 'aguardando';
      STATUS_RECEBIDA = 'recebida';
      STATUS_CONSUMIDA = 'consumida';
      STATUS_CANCELADA = 'cancelada';
      STATUS_EXPIRADA = 'expirada';
  private
    procedure LimparResiduos;
    procedure CancelarSessoesAbertasUsuario(AUsuarioId: Integer);
    function BuscarSessaoIdPorToken(const AToken: string): Integer;
    procedure MarcarSessaoExpirada(AModel: TObject; const ACorrelationId: string;
      const AIp: string = '');
  public
    class procedure Inicializar;
    class function GerarTokenSeguro: string;
    class function HashToken(const AToken: string): string;
    class function TokenFormatoValido(const AToken: string): Boolean;
    class function ValidarEMontarDataUrlFoto(const AFotoBase64: string;
      out AMimeType: string; out ATamanhoBytes: Int64): string;

    function CriarSessao(AUsuarioId: Integer;
      const ALogin, AIp, ACorrelationId: string): TJSONObject;
    function ConsultarSessao(ASessaoId, AUsuarioId: Integer;
      const ALogin, AIp, ACorrelationId: string): TJSONObject;
    procedure CancelarSessao(ASessaoId, AUsuarioId: Integer;
      const ALogin, AIp, ACorrelationId: string);

    function ValidarTokenPublico(const AToken: string): TJSONObject;
    function ReceberFotoPublica(const AToken, AFotoBase64, AIpOrigem,
      ACorrelationId: string): TJSONObject;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Hash,
  System.NetEncoding,
  System.StrUtils,
  Data.DB,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  UnitCapturaFotoSessao.Model,
  Storage.Service,
  Auditoria.Service,
  Logger.Utils;

{$IFDEF MSWINDOWS}
const
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;

function BCryptGenRandom(hAlgorithm: Pointer; pbBuffer: PByte;
  cbBuffer: Cardinal; dwFlags: Cardinal): Integer; stdcall; external 'bcrypt.dll';
{$ENDIF}

function FormatarIsoLocal(const ADataHora: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', ADataHora);
end;

{ TCapturaFotoService }

class procedure TCapturaFotoService.Inicializar;
var
  LModel: TModelCapturaFotoSessao;
begin
  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.CriaTabela;
  finally
    LModel.Free;
  end;
end;

class function TCapturaFotoService.GerarTokenSeguro: string;
var
  LBytes: TBytes;
  I: Integer;
  {$IFDEF MSWINDOWS}
  LStatus: Integer;
  {$ENDIF}
  {$IFDEF POSIX}
  LStream: TFileStream;
  LRead: Integer;
  {$ENDIF}
begin
  SetLength(LBytes, TOKEN_BYTES);
  {$IFDEF MSWINDOWS}
  LStatus := BCryptGenRandom(nil, @LBytes[0], Cardinal(Length(LBytes)), BCRYPT_USE_SYSTEM_PREFERRED_RNG);
  if LStatus <> 0 then
    raise Exception.CreateFmt('Falha ao gerar token seguro (BCryptGenRandom: 0x%x)', [LStatus]);
  {$ELSE}
  {$IFDEF POSIX}
  LStream := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    LRead := LStream.Read(LBytes[0], Length(LBytes));
    if LRead <> Length(LBytes) then
      raise Exception.Create('Falha ao ler entropia suficiente de /dev/urandom');
  finally
    LStream.Free;
  end;
  {$ELSE}
  raise Exception.Create('Plataforma sem CSPRNG configurado para geracao de token');
  {$ENDIF}
  {$ENDIF}

  Result := '';
  for I := 0 to High(LBytes) do
    Result := Result + LowerCase(IntToHex(LBytes[I], 2));
end;

class function TCapturaFotoService.HashToken(const AToken: string): string;
begin
  Result := LowerCase(THashSHA2.GetHashString(LowerCase(Trim(AToken)), THashSHA2.TSHA2Version.SHA256));
end;

class function TCapturaFotoService.TokenFormatoValido(const AToken: string): Boolean;
var
  LToken: string;
  C: Char;
begin
  LToken := Trim(AToken);
  if Length(LToken) <> (TOKEN_BYTES * 2) then
    Exit(False);

  for C in LToken do
  begin
    if not CharInSet(C, ['0'..'9', 'a'..'f', 'A'..'F']) then
      Exit(False);
  end;

  Result := True;
end;

class function TCapturaFotoService.ValidarEMontarDataUrlFoto(const AFotoBase64: string;
  out AMimeType: string; out ATamanhoBytes: Int64): string;
var
  LBruto: string;
  LMimeCliente: string;
  LMaxBase64Len: Int64;
  LBytes: TBytes;
  LTipo: TTipoArquivoStorage;
  LEncoder: TBase64Encoding;
begin
  AMimeType := '';
  ATamanhoBytes := 0;

  LBruto := Trim(AFotoBase64);
  if LBruto = '' then
    raise ECapturaFotoValidacao.Create('Imagem nao informada');

  LMaxBase64Len := (((Int64(MAX_FOTO_CAPTURA_BYTES) + 2) div 3) * 4) + 4096;
  if Int64(Length(LBruto)) > LMaxBase64Len then
    raise ECapturaFotoPayloadGrande.Create('Imagem excede o limite maximo permitido (2 MB)');

  LMimeCliente := '';
  try
    LBytes := TStorageService.DecodificarBase64(LBruto, LMimeCliente, MAX_FOTO_CAPTURA_BYTES);
  except
    on E: EStorageValidacao do
    begin
      if Pos('excede o limite', LowerCase(E.Message)) > 0 then
        raise ECapturaFotoPayloadGrande.Create(E.Message);
      raise ECapturaFotoValidacao.Create(E.Message);
    end;
  end;

  ATamanhoBytes := Length(LBytes);
  if ATamanhoBytes > MAX_FOTO_CAPTURA_BYTES then
    raise ECapturaFotoPayloadGrande.Create('Imagem excede o limite maximo permitido (2 MB)');

  LTipo := TStorageService.DetectarTipoPorBytes(LBytes);
  if not (LTipo in [tasJPEG, tasPNG, tasWEBP]) then
    raise ECapturaFotoValidacao.Create('Formato de imagem invalido. Aceito apenas JPEG, PNG ou WEBP');

  AMimeType := TStorageService.MimeTypeDoTipo(LTipo);
  LEncoder := TBase64Encoding.Create(0);
  try
    Result := Format('data:%s;base64,%s', [AMimeType, LEncoder.EncodeBytesToString(LBytes)]);
  finally
    LEncoder.Free;
  end;
end;

procedure TCapturaFotoService.LimparResiduos;
var
  LQuery: iQuery;
  LIdsExpirar: TList<Integer>;
  LIdsApagar: TList<Integer>;
  LAgora: TDateTime;
  LLimiteExclusao: TDateTime;
  LId: Integer;
  LModel: TModelCapturaFotoSessao;
begin
  try
    LAgora := TConstants.AgoraClinica;
    LLimiteExclusao := IncMinute(LAgora, -RETENCAO_LIMPEZA_MINUTOS);

    LIdsExpirar := TList<Integer>.Create;
    LIdsApagar := TList<Integer>.Create;
    try
      LQuery := TDatabase.Query;
      LQuery.Clear;
      LQuery.Add('SELECT CFS_ID FROM CAPTURA_FOTO_SESSAO');
      LQuery.Add('WHERE CFS_EXPIRA_EM < :AGORA');
      LQuery.Add('  AND CFS_STATUS IN (''aguardando'', ''recebida'')');
      LQuery.AddParam('AGORA', LAgora);
      LQuery.Open;
      while not LQuery.DataSet.Eof do
      begin
        LIdsExpirar.Add(LQuery.DataSet.FieldByName('CFS_ID').AsInteger);
        LQuery.DataSet.Next;
      end;

      LQuery.Clear;
      LQuery.Add('SELECT CFS_ID FROM CAPTURA_FOTO_SESSAO');
      LQuery.Add('WHERE CFS_EXPIRA_EM < :LIMITE');
      LQuery.Add('   OR (CFS_STATUS IN (''consumida'', ''cancelada'', ''expirada'') AND CFS_CRIADO_EM < :LIMITE)');
      LQuery.AddParam('LIMITE', LLimiteExclusao);
      LQuery.Open;
      while not LQuery.DataSet.Eof do
      begin
        LIdsApagar.Add(LQuery.DataSet.FieldByName('CFS_ID').AsInteger);
        LQuery.DataSet.Next;
      end;

      if (LIdsExpirar.Count > 0) or (LIdsApagar.Count > 0) then
      begin
        LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
        try
          for LId in LIdsExpirar do
          begin
            if LIdsApagar.Contains(LId) then
              Continue;
            LModel.Id := 0;
            LModel.BuscaDadosTabela(LId);
            if LModel.Id > 0 then
            begin
              LModel.Status := STATUS_EXPIRADA;
              LModel.FotoBase64 := '';
              LModel.SalvaNoBanco(1);
            end;
          end;

          for LId in LIdsApagar do
          begin
            LModel.Apagar(LId);
          end;
        finally
          LModel.Free;
        end;
      end;
    finally
      LIdsExpirar.Free;
      LIdsApagar.Free;
    end;
  except
    on E: Exception do
      TLogger.Warn('CapturaFotoService.LimparResiduos: ' + E.Message);
  end;
end;

procedure TCapturaFotoService.CancelarSessoesAbertasUsuario(AUsuarioId: Integer);
var
  LQuery: iQuery;
  LIds: TList<Integer>;
  LId: Integer;
  LModel: TModelCapturaFotoSessao;
begin
  LIds := TList<Integer>.Create;
  try
    LQuery := TDatabase.Query;
    LQuery.Clear;
    LQuery.Add('SELECT CFS_ID FROM CAPTURA_FOTO_SESSAO');
    LQuery.Add('WHERE CFS_CRIADO_POR = :USUARIO_ID AND CFS_STATUS = ''aguardando''');
    LQuery.AddParam('USUARIO_ID', AUsuarioId);
    LQuery.Open;
    while not LQuery.DataSet.Eof do
    begin
      LIds.Add(LQuery.DataSet.FieldByName('CFS_ID').AsInteger);
      LQuery.DataSet.Next;
    end;

    if LIds.Count > 0 then
    begin
      LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
      try
        for LId in LIds do
        begin
          LModel.Id := 0;
          LModel.BuscaDadosTabela(LId);
          if LModel.Id > 0 then
          begin
            LModel.Status := STATUS_CANCELADA;
            LModel.FotoBase64 := '';
            LModel.SalvaNoBanco(1);
          end;
        end;
      finally
        LModel.Free;
      end;
    end;
  finally
    LIds.Free;
  end;
end;

function TCapturaFotoService.BuscarSessaoIdPorToken(const AToken: string): Integer;
var
  LHash: string;
  LQuery: iQuery;
begin
  Result := 0;
  if not TokenFormatoValido(AToken) then
    Exit;

  LHash := HashToken(AToken);
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT CFS_ID FROM CAPTURA_FOTO_SESSAO');
  LQuery.Add('WHERE CFS_TOKEN_HASH = :HASH');
  LQuery.AddParam('HASH', LHash);
  LQuery.Open;
  if not LQuery.DataSet.IsEmpty then
    Result := LQuery.DataSet.FieldByName('CFS_ID').AsInteger;
end;

procedure TCapturaFotoService.MarcarSessaoExpirada(AModel: TObject;
  const ACorrelationId: string; const AIp: string);
var
  LModel: TModelCapturaFotoSessao;
begin
  LModel := TModelCapturaFotoSessao(AModel);
  LModel.Status := STATUS_EXPIRADA;
  LModel.FotoBase64 := '';
  LModel.SalvaNoBanco(1);
  TAuditoriaService.Registrar(
    LModel.CriadoPor,
    '',
    AIp,
    ACorrelationId,
    'EXPIRAR',
    'CAPTURA_FOTO',
    LModel.Id,
    'Sessao de captura expirada'
  );
end;

function TCapturaFotoService.CriarSessao(AUsuarioId: Integer;
  const ALogin, AIp, ACorrelationId: string): TJSONObject;
var
  LToken: string;
  LHash: string;
  LAgora: TDateTime;
  LExpiraEm: TDateTime;
  LModel: TModelCapturaFotoSessao;
begin
  if AUsuarioId <= 0 then
    raise ECapturaFotoValidacao.Create('Usuario autenticado invalido');

  LimparResiduos;
  CancelarSessoesAbertasUsuario(AUsuarioId);

  LToken := GerarTokenSeguro;
  LHash := HashToken(LToken);
  LAgora := TConstants.AgoraClinica;
  LExpiraEm := IncMinute(LAgora, TTL_MINUTOS);

  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.Id := LModel.GeraCodigo('CFS_ID');
    LModel.TokenHash := LHash;
    LModel.Status := STATUS_AGUARDANDO;
    LModel.CriadoPor := AUsuarioId;
    LModel.MimeType := '';
    LModel.FotoBase64 := '';
    LModel.IpEnvio := '';
    LModel.CriadoEm := LAgora;
    LModel.ExpiraEm := LExpiraEm;
    LModel.SalvaNoBanco(1);

    TAuditoriaService.Registrar(
      AUsuarioId,
      ALogin,
      AIp,
      ACorrelationId,
      'CRIAR',
      'CAPTURA_FOTO',
      LModel.Id,
      Format('Sessao de captura criada (TTL %d min)', [TTL_MINUTOS])
    );

    Result := TJSONObject.Create;
    Result.AddPair('id', TJSONNumber.Create(LModel.Id));
    Result.AddPair('token', LToken);
    Result.AddPair('status', STATUS_AGUARDANDO);
    Result.AddPair('expira_em', FormatarIsoLocal(LExpiraEm));
    Result.AddPair('ttl_segundos', TJSONNumber.Create(TTL_MINUTOS * 60));
  finally
    LModel.Free;
  end;
end;

function TCapturaFotoService.ConsultarSessao(ASessaoId, AUsuarioId: Integer;
  const ALogin, AIp, ACorrelationId: string): TJSONObject;
var
  LModel: TModelCapturaFotoSessao;
  LFoto: string;
  LMime: string;
  LAgora: TDateTime;
begin
  if ASessaoId <= 0 then
    raise ECapturaFotoValidacao.Create('Identificador de sessao invalido');
  if AUsuarioId <= 0 then
    raise ECapturaFotoValidacao.Create('Usuario autenticado invalido');

  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.Id := 0;
    LModel.BuscaDadosTabela(ASessaoId);
    if LModel.Id <= 0 then
      raise ECapturaFotoNaoEncontrada.Create('Sessao de captura nao encontrada');

    if LModel.CriadoPor <> AUsuarioId then
      raise ECapturaFotoProibida.Create('Acesso negado para esta sessao de captura');

    LAgora := TConstants.AgoraClinica;
    if (LModel.Status = STATUS_AGUARDANDO) and (LAgora > LModel.ExpiraEm) then
      MarcarSessaoExpirada(LModel, ACorrelationId, AIp);

    Result := TJSONObject.Create;
    Result.AddPair('id', TJSONNumber.Create(LModel.Id));

    if LModel.Status = STATUS_RECEBIDA then
    begin
      if (LAgora > IncMinute(LModel.ExpiraEm, 1)) and (Trim(LModel.FotoBase64) = '') then
      begin
        MarcarSessaoExpirada(LModel, ACorrelationId, AIp);
        Result.AddPair('status', STATUS_EXPIRADA);
      end
      else
      begin
        LFoto := LModel.FotoBase64;
        LMime := LModel.MimeType;
        // shortcut: single-use transition uses read-then-save via PortalORM; add conditional SQL UPDATE if concurrent duplicate polls/POSTs across instances occur
        LModel.Status := STATUS_CONSUMIDA;
        LModel.FotoBase64 := '';
        LModel.SalvaNoBanco(1);

        Result.AddPair('status', STATUS_RECEBIDA);
        Result.AddPair('foto', LFoto);
        Result.AddPair('mime_type', LMime);
      end;
    end
    else
      Result.AddPair('status', LModel.Status);

    Result.AddPair('expira_em', FormatarIsoLocal(LModel.ExpiraEm));
  finally
    LModel.Free;
  end;
end;

procedure TCapturaFotoService.CancelarSessao(ASessaoId, AUsuarioId: Integer;
  const ALogin, AIp, ACorrelationId: string);
var
  LModel: TModelCapturaFotoSessao;
begin
  if ASessaoId <= 0 then
    raise ECapturaFotoValidacao.Create('Identificador de sessao invalido');
  if AUsuarioId <= 0 then
    raise ECapturaFotoValidacao.Create('Usuario autenticado invalido');

  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.Id := 0;
    LModel.BuscaDadosTabela(ASessaoId);
    if LModel.Id <= 0 then
      raise ECapturaFotoNaoEncontrada.Create('Sessao de captura nao encontrada');

    if LModel.CriadoPor <> AUsuarioId then
      raise ECapturaFotoProibida.Create('Acesso negado para esta sessao de captura');

    if (LModel.Status = STATUS_AGUARDANDO) or (LModel.Status = STATUS_RECEBIDA) then
    begin
      LModel.Status := STATUS_CANCELADA;
      LModel.FotoBase64 := '';
      LModel.SalvaNoBanco(1);

      TAuditoriaService.Registrar(
        AUsuarioId,
        ALogin,
        AIp,
        ACorrelationId,
        'CANCELAR',
        'CAPTURA_FOTO',
        LModel.Id,
        'Sessao de captura cancelada pelo operador'
      );
    end;
  finally
    LModel.Free;
  end;
end;

function TCapturaFotoService.ValidarTokenPublico(const AToken: string): TJSONObject;
var
  LId: Integer;
  LModel: TModelCapturaFotoSessao;
  LAgora: TDateTime;
  LSegundosRestantes: Int64;
begin
  LId := BuscarSessaoIdPorToken(AToken);
  if LId <= 0 then
    raise ECapturaFotoNaoEncontrada.Create('Sessao invalida ou expirada');

  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.Id := 0;
    LModel.BuscaDadosTabela(LId);
    if LModel.Id <= 0 then
      raise ECapturaFotoNaoEncontrada.Create('Sessao invalida ou expirada');

    if LModel.Status <> STATUS_AGUARDANDO then
      raise ECapturaFotoExpirada.Create('Esta sessao de captura ja foi utilizada ou cancelada');

    LAgora := TConstants.AgoraClinica;
    if LAgora > LModel.ExpiraEm then
    begin
      MarcarSessaoExpirada(LModel, '', '');
      raise ECapturaFotoExpirada.Create('Sessao expirada. Gere um novo QR Code no computador.');
    end;

    if LAgora >= LModel.ExpiraEm then
      LSegundosRestantes := 0
    else
      LSegundosRestantes := SecondsBetween(LModel.ExpiraEm, LAgora);

    Result := TJSONObject.Create;
    Result.AddPair('valida', TJSONBool.Create(True));
    Result.AddPair('expira_em', FormatarIsoLocal(LModel.ExpiraEm));
    Result.AddPair('segundos_restantes', TJSONNumber.Create(LSegundosRestantes));
  finally
    LModel.Free;
  end;
end;

function TCapturaFotoService.ReceberFotoPublica(const AToken, AFotoBase64,
  AIpOrigem, ACorrelationId: string): TJSONObject;
var
  LId: Integer;
  LModel: TModelCapturaFotoSessao;
  LAgora: TDateTime;
  LMimeValidado: string;
  LTamanhoBytes: Int64;
  LDataUrlSeguro: string;
  LIpLimitado: string;
begin
  LId := BuscarSessaoIdPorToken(AToken);
  if LId <= 0 then
    raise ECapturaFotoNaoEncontrada.Create('Sessao invalida ou expirada');

  LIpLimitado := Copy(Trim(AIpOrigem), 1, 64);

  LModel := TModelCapturaFotoSessao.Create(TDatabase.Connection);
  try
    LModel.Id := 0;
    LModel.BuscaDadosTabela(LId);
    if LModel.Id <= 0 then
      raise ECapturaFotoNaoEncontrada.Create('Sessao invalida ou expirada');

    if LModel.Status <> STATUS_AGUARDANDO then
      raise ECapturaFotoExpirada.Create('Esta sessao de captura ja foi utilizada ou cancelada');

    LAgora := TConstants.AgoraClinica;
    if LAgora > LModel.ExpiraEm then
    begin
      MarcarSessaoExpirada(LModel, ACorrelationId, LIpLimitado);
      raise ECapturaFotoExpirada.Create('Sessao expirada. Gere um novo QR Code no computador.');
    end;

    LDataUrlSeguro := ValidarEMontarDataUrlFoto(AFotoBase64, LMimeValidado, LTamanhoBytes);

    LModel.Status := STATUS_RECEBIDA;
    LModel.MimeType := LMimeValidado;
    LModel.FotoBase64 := LDataUrlSeguro;
    LModel.IpEnvio := LIpLimitado;
    LModel.RecebidaEm := LAgora;
    LModel.SalvaNoBanco(1);

    TAuditoriaService.Registrar(
      LModel.CriadoPor,
      '',
      LIpLimitado,
      ACorrelationId,
      'RECEBER_FOTO',
      'CAPTURA_FOTO',
      LModel.Id,
      Format('Foto recebida (%s, %d bytes)', [LMimeValidado, LTamanhoBytes])
    );

    Result := TJSONObject.Create;
    Result.AddPair('recebida', TJSONBool.Create(True));
    Result.AddPair('mime_type', LMimeValidado);
    Result.AddPair('tamanho_bytes', TJSONNumber.Create(LTamanhoBytes));
  finally
    LModel.Free;
  end;
end;

end.
