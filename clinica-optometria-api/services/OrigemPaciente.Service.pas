unit OrigemPaciente.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EOrigemPacienteValidacao = class(Exception);
  EOrigemPacienteNaoEncontrada = class(Exception);

  TOrigemPacienteService = class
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

implementation

uses
  Data.DB,
  System.StrUtils,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitOrigemPaciente.Model;

const
  OPCOES_INICIAIS: array[0..5] of string = (
    'Indica' + #231 + #227 + 'o',
    'Instagram',
    'Google',
    'Facebook',
    'Conv' + #234 + 'nio / Parceria',
    'Fachada / Passou em frente'
  );

function Texto(const ADados: TJSONObject; const AChave: string): string;
begin
  if Assigned(ADados) then
    Result := Trim(ADados.GetValue<string>(AChave, ''))
  else
    Result := '';
end;

function OrigemJson(ADataSet: TDataSet): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(ADataSet.FieldByName('ORI_ID').AsInteger));
  Result.AddPair('nome', Trim(ADataSet.FieldByName('ORI_NOME').AsString));
  Result.AddPair('ativo', TJSONBool.Create(ADataSet.FieldByName('ORI_ATIVO').AsInteger = 1));
end;

class procedure TOrigemPacienteService.Inicializar;
var
  LModel: TModelOrigemPaciente;
  LQuery: iQuery;
  LNome: string;
begin
  LModel := TModelOrigemPaciente.Create(TDatabase.Connection);
  try
    LModel.CriaTabela;
  finally
    LModel.Free;
  end;

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM ORIGENS_PACIENTE');
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger = 0 then
  begin
    for LNome in OPCOES_INICIAIS do
    begin
      LModel := TModelOrigemPaciente.Create(TDatabase.Connection);
      try
        LModel.Id := LModel.GeraCodigo('ORI_ID');
        LModel.Nome := LNome;
        LModel.Ativo := 1;
        LModel.SalvaNoBanco(1);
      finally
        LModel.Free;
      end;
    end;
  end;
end;

class procedure TOrigemPacienteService.Validar(const ADados: TJSONObject;
  AIdIgnorar: Integer);
var
  LNome: string;
  LQuery: iQuery;
begin
  if not Assigned(ADados) then
    raise EOrigemPacienteValidacao.Create('Payload invalido');

  LNome := Texto(ADados, 'nome');
  if LNome = '' then
    raise EOrigemPacienteValidacao.Create('Nome da opcao e obrigatorio');
  if Length(LNome) > 100 then
    raise EOrigemPacienteValidacao.Create('Nome da opcao deve possuir no maximo 100 caracteres');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM ORIGENS_PACIENTE ');
  LQuery.Add('WHERE UPPER(TRIM(ORI_NOME)) = UPPER(:NOME) AND ORI_ID <> :ID');
  LQuery.AddParam('NOME', LNome);
  LQuery.AddParam('ID', AIdIgnorar);
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger > 0 then
    raise EOrigemPacienteValidacao.Create('Ja existe uma opcao cadastrada com este nome');
end;

class function TOrigemPacienteService.Listar(const ABusca,
  AStatus: string): TJSONArray;
var
  LQuery: iQuery;
  LStatus: string;
begin
  Result := TJSONArray.Create;
  LStatus := LowerCase(Trim(AStatus));
  if not MatchText(LStatus, ['', 'todos', 'ativo', 'inativo']) then
    raise EOrigemPacienteValidacao.Create('Status invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT ORI_ID, ORI_NOME, ORI_ATIVO ');
  LQuery.Add('FROM ORIGENS_PACIENTE WHERE 1 = 1 ');
  if Trim(ABusca) <> '' then
  begin
    LQuery.Add('AND UPPER(ORI_NOME) LIKE UPPER(:BUSCA) ');
    LQuery.AddParam('BUSCA', '%' + Trim(ABusca) + '%');
  end;
  if LStatus = 'ativo' then
    LQuery.Add('AND ORI_ATIVO = 1 ')
  else if LStatus = 'inativo' then
    LQuery.Add('AND ORI_ATIVO = 0 ');
  LQuery.Add('ORDER BY ORI_NOME');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    Result.AddElement(OrigemJson(LQuery.DataSet));
    LQuery.DataSet.Next;
  end;
end;

class function TOrigemPacienteService.ListarAtivas: TJSONArray;
begin
  Result := Listar('', 'ativo');
end;

class function TOrigemPacienteService.ObterPorId(AId: Integer): TJSONObject;
var
  LQuery: iQuery;
begin
  if AId <= 0 then
    raise EOrigemPacienteValidacao.Create('Opcao invalida');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT ORI_ID, ORI_NOME, ORI_ATIVO ');
  LQuery.Add('FROM ORIGENS_PACIENTE WHERE ORI_ID = :ID');
  LQuery.AddParam('ID', AId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EOrigemPacienteNaoEncontrada.Create('Opcao nao encontrada');
  Result := OrigemJson(LQuery.DataSet);
end;

class function TOrigemPacienteService.Criar(
  const ADados: TJSONObject): TJSONObject;
var
  LModel: TModelOrigemPaciente;
begin
  Validar(ADados, 0);
  LModel := TModelOrigemPaciente.Create(TDatabase.Connection);
  try
    LModel.Id := LModel.GeraCodigo('ORI_ID');
    LModel.Nome := Texto(ADados, 'nome');
    LModel.Ativo := 1;
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(LModel.Id);
  finally
    LModel.Free;
  end;
end;

class function TOrigemPacienteService.Atualizar(AId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LModel: TModelOrigemPaciente;
begin
  if AId <= 0 then
    raise EOrigemPacienteValidacao.Create('Opcao invalida');
  Validar(ADados, AId);
  LModel := TModelOrigemPaciente.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AId);
    if LModel.Id <= 0 then
      raise EOrigemPacienteNaoEncontrada.Create('Opcao nao encontrada');
    LModel.Nome := Texto(ADados, 'nome');
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(AId);
  finally
    LModel.Free;
  end;
end;

class function TOrigemPacienteService.DefinirAtivo(AId: Integer;
  AAtivo: Boolean): TJSONObject;
var
  LModel: TModelOrigemPaciente;
begin
  if AId <= 0 then
    raise EOrigemPacienteValidacao.Create('Opcao invalida');
  LModel := TModelOrigemPaciente.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AId);
    if LModel.Id <= 0 then
      raise EOrigemPacienteNaoEncontrada.Create('Opcao nao encontrada');
    LModel.Ativo := Ord(AAtivo);
    LModel.SalvaNoBanco(1);
    Result := ObterPorId(AId);
  finally
    LModel.Free;
  end;
end;

end.
