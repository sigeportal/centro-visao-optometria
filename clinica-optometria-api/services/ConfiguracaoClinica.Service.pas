unit ConfiguracaoClinica.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EConfiguracaoClinicaValidacao = class(Exception);

  TConfiguracaoClinicaService = class
  private
    class function Texto(ADados: TJSONObject; const ANome: string): string; static;
  public
    class procedure Inicializar;
    class function Obter: TJSONObject;
    class function Atualizar(AUsuarioId: Integer; ADados: TJSONObject): TJSONObject;
  end;

implementation

uses
  System.DateUtils,
  System.StrUtils,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  UnitConfiguracaoClinica.Model;

procedure GarantirCampoConfiguracaoClinica(const ACampo, ATipo: string);
var
  LQuery: iQuery;
begin
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) AS TOTAL FROM RDB$RELATION_FIELDS ');
  LQuery.Add('WHERE TRIM(RDB$RELATION_NAME) = ''CONFIGURACAO_CLINICA'' ');
  LQuery.Add('AND TRIM(RDB$FIELD_NAME) = ' + QuotedStr(UpperCase(Trim(ACampo))));
  LQuery.Open;
  if LQuery.DataSet.FieldByName('TOTAL').AsInteger = 0 then
  begin
    LQuery.Clear;
    LQuery.Add(Format('ALTER TABLE CONFIGURACAO_CLINICA ADD %s %s', [Trim(ACampo), Trim(ATipo)]));
    LQuery.ExecSQL;
  end;
end;

class function TConfiguracaoClinicaService.Texto(ADados: TJSONObject;
  const ANome: string): string;
begin
  if Assigned(ADados) then
    Result := Trim(ADados.GetValue<string>(ANome, ''))
  else
    Result := '';
end;

class procedure TConfiguracaoClinicaService.Inicializar;
var
  LModel: TModelConfiguracaoClinica;
  LQuery: iQuery;
begin
  LModel := TModelConfiguracaoClinica.Create(TDatabase.Connection);
  try
    LModel.CriaTabela;
  finally
    LModel.Free;
  end;

  GarantirCampoConfiguracaoClinica('CFG_IMPRIMIR_SOMENTE_CONTEUDO', 'SMALLINT DEFAULT 1 NOT NULL');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('UPDATE CONFIGURACAO_CLINICA SET CFG_IMPRIMIR_SOMENTE_CONTEUDO = 1 ');
  LQuery.Add('WHERE CFG_IMPRIMIR_SOMENTE_CONTEUDO IS NULL');
  LQuery.ExecSQL;

  LModel := TModelConfiguracaoClinica.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(1);
    if LModel.Id <= 0 then
    begin
      LModel.Id := 1;
      LModel.Nome := 'Centro Visao Optometria';
      LModel.Endereco := 'R. Severino Araujo 1316';
      LModel.Cidade := 'Fatima do Sul';
      LModel.Estado := 'MS';
      LModel.ImprimirSomenteConteudo := 1;
      LModel.AtualizadoEm := TConstants.AgoraClinica;
      LModel.SalvaNoBanco(1);
    end;
  finally
    LModel.Free;
  end;
end;

class function TConfiguracaoClinicaService.Obter: TJSONObject;
var
  LModel: TModelConfiguracaoClinica;
begin
  LModel := TModelConfiguracaoClinica.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(1);
    Result := TJSONObject.Create;
    Result.AddPair('id', TJSONNumber.Create(LModel.Id));
    Result.AddPair('nome', LModel.Nome);
    Result.AddPair('cnpj', LModel.Cnpj);
    Result.AddPair('telefone', LModel.Telefone);
    Result.AddPair('endereco', LModel.Endereco);
    Result.AddPair('cidade', LModel.Cidade);
    Result.AddPair('estado', LModel.Estado);
    Result.AddPair('cep', LModel.Cep);
    Result.AddPair('imprimir_somente_conteudo', TJSONBool.Create(LModel.ImprimirSomenteConteudo <> 0));
    Result.AddPair('atualizado_por', TJSONNumber.Create(LModel.AtualizadoPor));
    if LModel.AtualizadoEm > 0 then
      Result.AddPair('atualizado_em', DateToISO8601(LModel.AtualizadoEm, False))
    else
      Result.AddPair('atualizado_em', TJSONNull.Create);
  finally
    LModel.Free;
  end;
end;

class function TConfiguracaoClinicaService.Atualizar(AUsuarioId: Integer;
  ADados: TJSONObject): TJSONObject;
var
  LModel: TModelConfiguracaoClinica;
  LImprimirSomenteConteudo: TJSONValue;
begin
  if not Assigned(ADados) then
    raise EConfiguracaoClinicaValidacao.Create('Payload invalido');
  if Texto(ADados, 'nome') = '' then
    raise EConfiguracaoClinicaValidacao.Create('Nome da clinica e obrigatorio');
  if Length(Texto(ADados, 'estado')) > 2 then
    raise EConfiguracaoClinicaValidacao.Create('UF deve possuir no maximo 2 caracteres');

  LModel := TModelConfiguracaoClinica.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(1);
    LModel.Nome := Texto(ADados, 'nome');
    LModel.Cnpj := Texto(ADados, 'cnpj');
    LModel.Telefone := Texto(ADados, 'telefone');
    LModel.Endereco := Texto(ADados, 'endereco');
    LModel.Cidade := Texto(ADados, 'cidade');
    LModel.Estado := UpperCase(Texto(ADados, 'estado'));
    LModel.Cep := Texto(ADados, 'cep');
    LImprimirSomenteConteudo := ADados.GetValue('imprimir_somente_conteudo');
    if Assigned(LImprimirSomenteConteudo) then
    begin
      if SameText(LImprimirSomenteConteudo.Value, 'true') or (LImprimirSomenteConteudo.Value = '1') then
        LModel.ImprimirSomenteConteudo := 1
      else
        LModel.ImprimirSomenteConteudo := 0;
    end;
    LModel.AtualizadoPor := AUsuarioId;
    LModel.AtualizadoEm := TConstants.AgoraClinica;
    LModel.SalvaNoBanco(1);
  finally
    LModel.Free;
  end;
  Result := Obter;
end;

end.
