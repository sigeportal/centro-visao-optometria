unit Parceria.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EParceriaValidacao = class(Exception);
  EParceriaNaoEncontrada = class(Exception);

  TParceriaService = class
  private
    class procedure Validar(const ADados: TJSONObject; AIdIgnorar: Integer);
  public
    class procedure Inicializar;
    class function Listar(const ABusca, AStatus: string): TJSONArray;
    class function ListarAtivas: TJSONArray;
    class function ObterPorId(AId: Integer): TJSONObject;
    class function Criar(const ADados: TJSONObject): TJSONObject;
    class function Atualizar(AId: Integer; const ADados: TJSONObject): TJSONObject;
    class function DefinirAtivo(AId: Integer; AAtivo: Boolean): TJSONObject;
  end;

  function BytesToWin1252(const ABytes: TBytes): string;
  
implementation

uses
  Data.DB,
  System.StrUtils,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitFunctions,
  UnitParceria.Model;

function Texto(const ADados: TJSONObject; const AChave: string): string;
begin
  if Assigned(ADados) then
    Result := Trim(ADados.GetValue<string>(AChave, ''))
  else
    Result := '';
end;

function SomenteDigitos(const AValor: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AValor) do
    if CharInSet(AValor[I], ['0'..'9']) then
      Result := Result + AValor[I];
end;

function ParceriaJson(ADataSet: TDataSet): TJSONObject;
var
  LFieldPortalAtivo: TField;
  LFieldUsuarios: TField;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(ADataSet.FieldByName('PAR_ID').AsInteger));
  Result.AddPair('nome', Trim(ADataSet.FieldByName('PAR_NOME').AsString));
  Result.AddPair('cnpj', Trim(ADataSet.FieldByName('PAR_CNPJ').AsString));
  Result.AddPair('telefone', Trim(ADataSet.FieldByName('PAR_TELEFONE').AsString));
  Result.AddPair('email', Trim(ADataSet.FieldByName('PAR_EMAIL').AsString));
  Result.AddPair('responsavel', Trim(ADataSet.FieldByName('PAR_RESPONSAVEL').AsString));
  Result.AddPair('endereco', Trim(ADataSet.FieldByName('PAR_ENDERECO').AsString));
  Result.AddPair('cidade', Trim(ADataSet.FieldByName('PAR_CIDADE').AsString));
  Result.AddPair('estado', Trim(ADataSet.FieldByName('PAR_UF').AsString));
  Result.AddPair('ativo', TJSONBool.Create(ADataSet.FieldByName('PAR_ATIVO').AsInteger = 1));
  LFieldPortalAtivo := ADataSet.FindField('PORTAL_ATIVO');
  if Assigned(LFieldPortalAtivo) then
    Result.AddPair('portal_ativo', TJSONBool.Create(LFieldPortalAtivo.AsInteger = 1))
  else
    Result.AddPair('portal_ativo', TJSONBool.Create(False));
  LFieldUsuarios := ADataSet.FindField('PORTAL_USUARIOS_ATIVOS');
  if Assigned(LFieldUsuarios) then
    Result.AddPair('portal_usuarios_ativos', TJSONNumber.Create(LFieldUsuarios.AsInteger))
  else
    Result.AddPair('portal_usuarios_ativos', TJSONNumber.Create(0));
end;

procedure GarantirCampoParceria(const ACampo, ATipo: string);
var
  LQuery: iQuery;
begin
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) AS TOTAL FROM RDB$RELATION_FIELDS ');
  LQuery.Add('WHERE TRIM(RDB$RELATION_NAME) = ''PARCERIAS'' ');
  LQuery.Add('AND TRIM(RDB$FIELD_NAME) = :CAMPO');
  LQuery.AddParam('CAMPO', UpperCase(Trim(ACampo)));
  LQuery.Open;
  if LQuery.DataSet.FieldByName('TOTAL').AsInteger = 0 then
  begin
    LQuery.Clear;
    LQuery.Add(Format('ALTER TABLE PARCERIAS ADD %s %s', [Trim(ACampo), Trim(ATipo)]));
    LQuery.ExecSQL;
  end;
end;

function BytesToWin1252(const ABytes: TBytes): string;
const
  // Mapeamento dos bytes $80..$9F do Windows-1252 para Unicode
  CP1252_80_9F: array[$80..$9F] of Word = (
    $20AC, $0081, $201A, $0192, $201E, $2026, $2020, $2021,
    $02C6, $2030, $0160, $2039, $0152, $008D, $017D, $008F,
    $0090, $2018, $2019, $201C, $201D, $2022, $2013, $2014,
    $02DC, $2122, $0161, $203A, $0153, $009D, $017E, $0178
  );
var
  I: Integer;
  B: Byte;
begin
  SetLength(Result, Length(ABytes));
  for I := 0 to High(ABytes) do
  begin
    B := ABytes[I];
    if (B >= $80) and (B <= $9F) then
      Result[I + 1] := Char(CP1252_80_9F[B])
    else
      Result[I + 1] := Char(B);
  end;
end;

function LerTextoSeguro(AField: TField): string;
var
  LBytes: TBytes;
begin
  Result := '';
  if (not Assigned(AField)) or AField.IsNull then
    Exit;
  LBytes := AField.AsBytes;
  if Length(LBytes) = 0 then
    Exit(Trim(AField.AsString));
  try
    Result := TEncoding.UTF8.GetString(LBytes);
    if Pos(#$FFFD, Result) > 0 then
      Result := BytesToWin1252(LBytes);
  except
    on EEncodingError do
      Result := BytesToWin1252(LBytes);
  end;
  Result := Trim(Result);
end;

class procedure TParceriaService.Inicializar;
var
  LModel: TModelParceria;
  LQuery: iQuery;
  LUpdate: iQuery;
  LId: Integer;
  LCidadeTexto, LCidadeNorm: string;
begin
  LModel := TModelParceria.Create(TDatabase.Connection);
  try
    LModel.CriaTabela;
  finally
    LModel.Free;
  end;

  GarantirCampoParceria('PAR_CIDADE_NORM', 'VARCHAR(100)');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PAR_ID, PAR_CIDADE, PAR_CIDADE_NORM FROM PARCERIAS ');
  LQuery.Add('WHERE PAR_CIDADE IS NOT NULL');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    if Trim(LQuery.DataSet.FieldByName('PAR_CIDADE_NORM').AsString) = '' then
    begin
      LCidadeTexto := LerTextoSeguro(LQuery.DataSet.FieldByName('PAR_CIDADE'));
      if LCidadeTexto <> '' then
      begin
        LId := LQuery.DataSet.FieldByName('PAR_ID').AsInteger;
        LCidadeNorm := NormalizarTextoBusca(LCidadeTexto);
        LUpdate := TDatabase.Query;
        LUpdate.Clear;
        LUpdate.Add('UPDATE PARCERIAS SET PAR_CIDADE_NORM = :NORM WHERE PAR_ID = :ID');
        LUpdate.AddParam('NORM', LCidadeNorm);
        LUpdate.AddParam('ID', LId);
        LUpdate.ExecSQL;
      end;
    end;
    LQuery.DataSet.Next;
  end;
end;

class procedure TParceriaService.Validar(const ADados: TJSONObject;
  AIdIgnorar: Integer);
var
  LNome, LCnpj, LEmail, LUf: string;
  LQuery: iQuery;
begin
  if not Assigned(ADados) then
    raise EParceriaValidacao.Create('Payload invalido');
  LNome := Texto(ADados, 'nome');
  LCnpj := SomenteDigitos(Texto(ADados, 'cnpj'));
  LEmail := LowerCase(Texto(ADados, 'email'));
  LUf := UpperCase(Texto(ADados, 'estado'));
  if LNome = '' then
    raise EParceriaValidacao.Create('Nome da parceria e obrigatorio');
  if Length(LNome) > 150 then
    raise EParceriaValidacao.Create('Nome deve possuir no maximo 150 caracteres');
  if (LCnpj <> '') and (Length(LCnpj) <> 14) then
    raise EParceriaValidacao.Create('CNPJ deve possuir 14 digitos');
  if Length(Texto(ADados, 'telefone')) > 20 then
    raise EParceriaValidacao.Create('Telefone deve possuir no maximo 20 caracteres');
  if Length(LEmail) > 150 then
    raise EParceriaValidacao.Create('Email deve possuir no maximo 150 caracteres');
  if (LEmail <> '') and ((Pos('@', LEmail) <= 1) or
    (Pos('.', Copy(LEmail, Pos('@', LEmail) + 2, MaxInt)) = 0)) then
    raise EParceriaValidacao.Create('Email invalido');
  if Length(LUf) > 2 then
    raise EParceriaValidacao.Create('UF deve possuir no maximo 2 caracteres');
  if Length(Texto(ADados, 'responsavel')) > 120 then
    raise EParceriaValidacao.Create('Responsavel deve possuir no maximo 120 caracteres');
  if Length(Texto(ADados, 'endereco')) > 200 then
    raise EParceriaValidacao.Create('Endereco deve possuir no maximo 200 caracteres');
  if Length(Texto(ADados, 'cidade')) > 100 then
    raise EParceriaValidacao.Create('Cidade deve possuir no maximo 100 caracteres');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM PARCERIAS WHERE UPPER(TRIM(PAR_NOME)) = UPPER(:NOME) ');
  LQuery.Add('AND PAR_ID <> :ID');
  LQuery.AddParam('NOME', LNome);
  LQuery.AddParam('ID', AIdIgnorar);
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger > 0 then
    raise EParceriaValidacao.Create('Ja existe uma parceria com este nome');
  if LCnpj <> '' then
  begin
    LQuery.Clear;
    LQuery.Add('SELECT COUNT(*) FROM PARCERIAS WHERE PAR_CNPJ = :CNPJ AND PAR_ID <> :ID');
    LQuery.AddParam('CNPJ', LCnpj);
    LQuery.AddParam('ID', AIdIgnorar);
    LQuery.Open;
    if LQuery.DataSet.Fields[0].AsInteger > 0 then
      raise EParceriaValidacao.Create('CNPJ ja cadastrado para outra parceria');
  end;
end;

class function TParceriaService.Listar(const ABusca,
  AStatus: string): TJSONArray;
var
  LQuery: iQuery;
  LStatus: string;
begin
  Result := TJSONArray.Create;
  LStatus := LowerCase(Trim(AStatus));
  if not MatchText(LStatus, ['', 'todos', 'ativo', 'inativo']) then
    raise EParceriaValidacao.Create('Status invalido');
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT P.PAR_ID, P.PAR_NOME, P.PAR_CNPJ, P.PAR_TELEFONE, P.PAR_EMAIL, ');
  LQuery.Add('P.PAR_RESPONSAVEL, P.PAR_ENDERECO, P.PAR_CIDADE, P.PAR_UF, P.PAR_ATIVO, ');
  LQuery.Add('COALESCE(PC.PCO_PORTAL_ATIVO, 0) AS PORTAL_ATIVO, ');
  LQuery.Add('(SELECT COUNT(*) FROM PARCERIA_USUARIOS PU WHERE PU.PUS_PARCERIA_ID = P.PAR_ID AND PU.PUS_ATIVO = 1) AS PORTAL_USUARIOS_ATIVOS ');
  LQuery.Add('FROM PARCERIAS P ');
  LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = P.PAR_ID ');
  LQuery.Add('WHERE 1 = 1 ');
  if Trim(ABusca) <> '' then
  begin
    LQuery.Add('AND (UPPER(P.PAR_NOME) LIKE UPPER(:BUSCA) OR P.PAR_CNPJ LIKE :BUSCA ');
    LQuery.Add('OR UPPER(COALESCE(P.PAR_RESPONSAVEL, '''')) LIKE UPPER(:BUSCA) ');
    LQuery.Add('OR UPPER(COALESCE(P.PAR_CIDADE, '''')) LIKE UPPER(:BUSCA)) ');
    LQuery.AddParam('BUSCA', '%' + Trim(ABusca) + '%');
  end;
  if LStatus = 'ativo' then
    LQuery.Add('AND P.PAR_ATIVO = 1 ')
  else if LStatus = 'inativo' then
    LQuery.Add('AND P.PAR_ATIVO = 0 ');
  LQuery.Add('ORDER BY P.PAR_NOME');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    Result.AddElement(ParceriaJson(LQuery.DataSet));
    LQuery.DataSet.Next;
  end;
end;

class function TParceriaService.ListarAtivas: TJSONArray;
begin
  Result := Listar('', 'ativo');
end;

class function TParceriaService.ObterPorId(AId: Integer): TJSONObject;
var
  LQuery: iQuery;
begin
  if AId <= 0 then
    raise EParceriaValidacao.Create('Parceria invalida');
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT P.PAR_ID, P.PAR_NOME, P.PAR_CNPJ, P.PAR_TELEFONE, P.PAR_EMAIL, ');
  LQuery.Add('P.PAR_RESPONSAVEL, P.PAR_ENDERECO, P.PAR_CIDADE, P.PAR_UF, P.PAR_ATIVO, ');
  LQuery.Add('COALESCE(PC.PCO_PORTAL_ATIVO, 0) AS PORTAL_ATIVO, ');
  LQuery.Add('(SELECT COUNT(*) FROM PARCERIA_USUARIOS PU WHERE PU.PUS_PARCERIA_ID = P.PAR_ID AND PU.PUS_ATIVO = 1) AS PORTAL_USUARIOS_ATIVOS ');
  LQuery.Add('FROM PARCERIAS P ');
  LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = P.PAR_ID ');
  LQuery.Add('WHERE P.PAR_ID = :ID');
  LQuery.AddParam('ID', AId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EParceriaNaoEncontrada.Create('Parceria nao encontrada');
  Result := ParceriaJson(LQuery.DataSet);
end;

class function TParceriaService.Criar(const ADados: TJSONObject): TJSONObject;
var
  LModel: TModelParceria;
begin
  Validar(ADados, 0);
  LModel := TModelParceria.Create(TDatabase.Connection);
  try
    LModel.Id := LModel.GeraCodigo('PAR_ID');
    LModel.Nome := Texto(ADados, 'nome');
    LModel.Cnpj := SomenteDigitos(Texto(ADados, 'cnpj'));
    LModel.Telefone := Texto(ADados, 'telefone');
    LModel.Email := LowerCase(Texto(ADados, 'email'));
    LModel.Responsavel := Texto(ADados, 'responsavel');
    LModel.Endereco := Texto(ADados, 'endereco');
    LModel.Cidade := Texto(ADados, 'cidade');
    LModel.Uf := UpperCase(Texto(ADados, 'estado'));
    LModel.CidadeNorm := NormalizarTextoBusca(LModel.Cidade);
    LModel.Ativo := 1;
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(LModel.Id);
  finally
    LModel.Free;
  end;
end;

class function TParceriaService.Atualizar(AId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LModel: TModelParceria;
begin
  if AId <= 0 then
    raise EParceriaValidacao.Create('Parceria invalida');
  Validar(ADados, AId);
  LModel := TModelParceria.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AId);
    if LModel.Id <= 0 then
      raise EParceriaNaoEncontrada.Create('Parceria nao encontrada');
    LModel.Nome := Texto(ADados, 'nome');
    LModel.Cnpj := SomenteDigitos(Texto(ADados, 'cnpj'));
    LModel.Telefone := Texto(ADados, 'telefone');
    LModel.Email := LowerCase(Texto(ADados, 'email'));
    LModel.Responsavel := Texto(ADados, 'responsavel');
    LModel.Endereco := Texto(ADados, 'endereco');
    LModel.Cidade := Texto(ADados, 'cidade');
    LModel.Uf := UpperCase(Texto(ADados, 'estado'));
    LModel.CidadeNorm := NormalizarTextoBusca(LModel.Cidade);
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(AId);
  finally
    LModel.Free;
  end;
end;

class function TParceriaService.DefinirAtivo(AId: Integer;
  AAtivo: Boolean): TJSONObject;
var
  LModel: TModelParceria;
begin
  if AId <= 0 then
    raise EParceriaValidacao.Create('Parceria invalida');
  LModel := TModelParceria.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AId);
    if LModel.Id <= 0 then
      raise EParceriaNaoEncontrada.Create('Parceria nao encontrada');
    LModel.Ativo := Ord(AAtivo);
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(AId);
  finally
    LModel.Free;
  end;
end;

end.
