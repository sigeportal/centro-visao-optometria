unit ParceriaPortalAdmin.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EParceriaPortalValidacao = class(Exception);
  EParceriaPortalNaoEncontrado = class(Exception);

  TParceriaPortalAdminService = class
  public
    class procedure Inicializar;
    class function ObterConfigPortal(AParceriaId: Integer): TJSONObject;
    class function SalvarConfigPortal(AParceriaId, AUsuarioId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function ListarUsuarios(AParceriaId: Integer): TJSONArray;
    class function CriarUsuario(AParceriaId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function AtualizarUsuario(AParceriaId, AUsuarioId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function DefinirUsuarioAtivo(AParceriaId, AUsuarioId: Integer;
      AAtivo: Boolean): TJSONObject;
    class procedure RedefinirSenhaUsuario(AParceriaId, AUsuarioId: Integer;
      const ADados: TJSONObject);
  end;

implementation

uses
  Data.DB,
  System.Generics.Collections,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  UnitFunctions,
  Security.Password,
  UnitParceriaConfig.Model,
  UnitParceriaProcedimento.Model,
  UnitParceriaProfissional.Model,
  UnitParceriaUsuario.Model,
  UnitAgendaDisponibilidade.Model,
  UnitAgendaDisponibilidadePausa.Model,
  UnitNotificacaoParceiro.Model;

function TextoJSON(const ADados: TJSONObject; const AChave: string): string;
begin
  if Assigned(ADados) then
    Result := Trim(ADados.GetValue<string>(AChave, ''))
  else
    Result := '';
end;

function BoolJSON(const ADados: TJSONObject; const AChave: string;
  APadrao: Boolean): Boolean;
var
  LVal: TJSONValue;
begin
  Result := APadrao;
  if not Assigned(ADados) then
    Exit;
  LVal := ADados.GetValue(AChave);
  if Assigned(LVal) and not (LVal is TJSONNull) then
  begin
    if LVal is TJSONBool then
      Result := TJSONBool(LVal).AsBoolean
    else if LVal is TJSONNumber then
      Result := TJSONNumber(LVal).AsInt <> 0
    else
      Result := SameText(Trim(LVal.Value), 'true') or (Trim(LVal.Value) = '1');
  end;
end;

function NormalizarLoginParceiro(const ALogin: string): string;
begin
  Result := LowerCase(Trim(ALogin));
  if Result = '' then
    raise EParceriaPortalValidacao.Create('Login e obrigatorio');
  if (Length(Result) < 3) or (Length(Result) > 60) then
    raise EParceriaPortalValidacao.Create('Login deve possuir entre 3 e 60 caracteres');
  if Pos(' ', Result) > 0 then
    raise EParceriaPortalValidacao.Create('Login nao pode conter espacos');
end;

procedure ValidarSenhaParceiro(const ASenha, AConfirmacao: string);
begin
  if Length(ASenha) < 8 then
    raise EParceriaPortalValidacao.Create('Senha deve possuir no minimo 8 caracteres');
  if ASenha <> AConfirmacao then
    raise EParceriaPortalValidacao.Create('Confirmacao de senha nao confere');
end;

procedure GarantirParceriaExiste(AParceriaId: Integer; out ACidade, AUf: string);
var
  LQuery: iQuery;
begin
  if AParceriaId <= 0 then
    raise EParceriaPortalValidacao.Create('Parceria invalida');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PAR_ID, PAR_CIDADE, PAR_UF FROM PARCERIAS WHERE PAR_ID = :ID');
  LQuery.AddParam('ID', AParceriaId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EParceriaPortalNaoEncontrado.Create('Parceria nao encontrada');

  ACidade := Trim(LQuery.DataSet.FieldByName('PAR_CIDADE').AsString);
  AUf := Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString);
end;

function UsuarioParceriaJson(ADataSet: TDataSet): TJSONObject;
var
  LCriadoEm, LUltimoLogin: TDateTime;
begin
  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(ADataSet.FieldByName('PUS_ID').AsInteger));
  Result.AddPair('parceria_id', TJSONNumber.Create(ADataSet.FieldByName('PUS_PARCERIA_ID').AsInteger));
  Result.AddPair('nome', Trim(ADataSet.FieldByName('PUS_NOME').AsString));
  Result.AddPair('login', Trim(ADataSet.FieldByName('PUS_LOGIN').AsString));
  Result.AddPair('ativo', TJSONBool.Create(ADataSet.FieldByName('PUS_ATIVO').AsInteger = 1));

  if not ADataSet.FieldByName('PUS_CRIADO_EM').IsNull then
  begin
    LCriadoEm := ADataSet.FieldByName('PUS_CRIADO_EM').AsDateTime;
    Result.AddPair('criado_em', FormatClinicDateISO(LCriadoEm));
  end
  else
    Result.AddPair('criado_em', TJSONNull.Create);

  if not ADataSet.FieldByName('PUS_ULTIMO_LOGIN_EM').IsNull then
  begin
    LUltimoLogin := ADataSet.FieldByName('PUS_ULTIMO_LOGIN_EM').AsDateTime;
    Result.AddPair('ultimo_login_em', FormatClinicDateISO(LUltimoLogin));
  end
  else
    Result.AddPair('ultimo_login_em', TJSONNull.Create);
end;

class procedure TParceriaPortalAdminService.Inicializar;
var
  LConfig: TModelParceriaConfig;
  LProc: TModelParceriaProcedimento;
  LProf: TModelParceriaProfissional;
  LUsuario: TModelParceriaUsuario;
  LDisp: TModelAgendaDisponibilidade;
  LPausa: TModelAgendaDisponibilidadePausa;
  LNotif: TModelNotificacaoParceiro;
begin
  LConfig := TModelParceriaConfig.Create(TDatabase.Connection);
  try
    LConfig.CriaTabela;
  finally
    LConfig.Free;
  end;

  LProc := TModelParceriaProcedimento.Create(TDatabase.Connection);
  try
    LProc.CriaTabela;
  finally
    LProc.Free;
  end;

  LProf := TModelParceriaProfissional.Create(TDatabase.Connection);
  try
    LProf.CriaTabela;
  finally
    LProf.Free;
  end;

  LUsuario := TModelParceriaUsuario.Create(TDatabase.Connection);
  try
    LUsuario.CriaTabela;
  finally
    LUsuario.Free;
  end;

  LDisp := TModelAgendaDisponibilidade.Create(TDatabase.Connection);
  try
    LDisp.CriaTabela;
  finally
    LDisp.Free;
  end;

  LPausa := TModelAgendaDisponibilidadePausa.Create(TDatabase.Connection);
  try
    LPausa.CriaTabela;
  finally
    LPausa.Free;
  end;

  LNotif := TModelNotificacaoParceiro.Create(TDatabase.Connection);
  try
    LNotif.CriaTabela;
  finally
    LNotif.Free;
  end;
end;

class function TParceriaPortalAdminService.ObterConfigPortal(AParceriaId: Integer): TJSONObject;
var
  LQuery: iQuery;
  LParceriaObj, LConfigObj, LItemObj: TJSONObject;
  LProcIds, LProfIds, LProcsDisp, LProfsDisp: TJSONArray;
begin
  if AParceriaId <= 0 then
    raise EParceriaPortalValidacao.Create('Parceria invalida');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PAR_ID, PAR_NOME, PAR_CIDADE, PAR_UF, PAR_ATIVO ');
  LQuery.Add('FROM PARCERIAS WHERE PAR_ID = :ID');
  LQuery.AddParam('ID', AParceriaId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EParceriaPortalNaoEncontrado.Create('Parceria nao encontrada');

  LParceriaObj := TJSONObject.Create;
  LParceriaObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PAR_ID').AsInteger));
  LParceriaObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PAR_NOME').AsString));
  LParceriaObj.AddPair('cidade', Trim(LQuery.DataSet.FieldByName('PAR_CIDADE').AsString));
  LParceriaObj.AddPair('estado', Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString));
  LParceriaObj.AddPair('ativo', TJSONBool.Create(LQuery.DataSet.FieldByName('PAR_ATIVO').AsInteger = 1));

  LConfigObj := TJSONObject.Create;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PCO_PORTAL_ATIVO, PCO_PODE_EDITAR, PCO_PODE_CANCELAR, ');
  LQuery.Add('PCO_VER_AGENDAMENTOS, PCO_VER_RELATORIOS ');
  LQuery.Add('FROM PARCERIA_CONFIG WHERE PCO_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
  begin
    LConfigObj.AddPair('portal_ativo', TJSONBool.Create(False));
    LConfigObj.AddPair('pode_editar', TJSONBool.Create(True));
    LConfigObj.AddPair('pode_cancelar', TJSONBool.Create(True));
    LConfigObj.AddPair('ver_agendamentos', TJSONBool.Create(True));
    LConfigObj.AddPair('ver_relatorios', TJSONBool.Create(True));
  end
  else
  begin
    LConfigObj.AddPair('portal_ativo', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_PORTAL_ATIVO').AsInteger = 1));
    LConfigObj.AddPair('pode_editar', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_PODE_EDITAR').AsInteger = 1));
    LConfigObj.AddPair('pode_cancelar', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_PODE_CANCELAR').AsInteger = 1));
    LConfigObj.AddPair('ver_agendamentos', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_VER_AGENDAMENTOS').AsInteger = 1));
    LConfigObj.AddPair('ver_relatorios', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_VER_RELATORIOS').AsInteger = 1));
  end;

  LProcIds := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT PPR_PROCEDIMENTO_ID FROM PARCERIA_PROCEDIMENTOS ');
  LQuery.Add('WHERE PPR_PARCERIA_ID = :PARCERIA_ID ORDER BY PPR_PROCEDIMENTO_ID');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LProcIds.Add(LQuery.DataSet.FieldByName('PPR_PROCEDIMENTO_ID').AsInteger);
    LQuery.DataSet.Next;
  end;

  LProfIds := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT PPF_PROFISSIONAL_ID FROM PARCERIA_PROFISSIONAIS ');
  LQuery.Add('WHERE PPF_PARCERIA_ID = :PARCERIA_ID ORDER BY PPF_PROFISSIONAL_ID');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LProfIds.Add(LQuery.DataSet.FieldByName('PPF_PROFISSIONAL_ID').AsInteger);
    LQuery.DataSet.Next;
  end;

  LProcsDisp := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT PRO_ID, PRO_NOME, PRO_DURACAO_MINUTOS ');
  LQuery.Add('FROM PROCEDIMENTOS WHERE PRO_ATIVO = 1 ORDER BY PRO_NOME');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LItemObj := TJSONObject.Create;
    LItemObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PRO_ID').AsInteger));
    LItemObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PRO_NOME').AsString));
    LItemObj.AddPair('duracao_minutos', TJSONNumber.Create(LQuery.DataSet.FieldByName('PRO_DURACAO_MINUTOS').AsInteger));
    LProcsDisp.AddElement(LItemObj);
    LQuery.DataSet.Next;
  end;

  LProfsDisp := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT FUN_CODIGO, FUN_NOME FROM FUNCIONARIOS ');
  LQuery.Add('WHERE UPPER(TRIM(COALESCE(FUN_ESTADO, ''''))) = ''ATIVO'' ');
  LQuery.Add('AND COALESCE(FUN_ATENDE, 0) = 1 ORDER BY FUN_NOME');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LItemObj := TJSONObject.Create;
    LItemObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('FUN_CODIGO').AsInteger));
    LItemObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('FUN_NOME').AsString));
    LProfsDisp.AddElement(LItemObj);
    LQuery.DataSet.Next;
  end;

  Result := TJSONObject.Create;
  Result.AddPair('parceria', LParceriaObj);
  Result.AddPair('config', LConfigObj);
  Result.AddPair('procedimento_ids', LProcIds);
  Result.AddPair('profissional_ids', LProfIds);
  Result.AddPair('procedimentos_disponiveis', LProcsDisp);
  Result.AddPair('profissionais_disponiveis', LProfsDisp);
  Result.AddPair('usuarios', ListarUsuarios(AParceriaId));
end;

class function TParceriaPortalAdminService.SalvarConfigPortal(AParceriaId,
  AUsuarioId: Integer; const ADados: TJSONObject): TJSONObject;
var
  LCidade, LUf: string;
  LPortalAtivo, LPodeEditar, LPodeCancelar, LVerAgendamentos, LVerRelatorios: Boolean;
  LProcArr, LProfArr: TJSONArray;
  LProcIds, LProfIds: TList<Integer>;
  I, LItemId, LConfigId: Integer;
  LQuery: iQuery;
  LConfigModel: TModelParceriaConfig;
  LProcModel: TModelParceriaProcedimento;
  LProfModel: TModelParceriaProfissional;
begin
  if not Assigned(ADados) then
    raise EParceriaPortalValidacao.Create('Payload invalido');

  GarantirParceriaExiste(AParceriaId, LCidade, LUf);

  LPortalAtivo := BoolJSON(ADados, 'portal_ativo', False);
  LPodeEditar := BoolJSON(ADados, 'pode_editar', True);
  LPodeCancelar := BoolJSON(ADados, 'pode_cancelar', True);
  LVerAgendamentos := BoolJSON(ADados, 'ver_agendamentos', True);
  LVerRelatorios := BoolJSON(ADados, 'ver_relatorios', True);

  if LPortalAtivo and ((LCidade = '') or (LUf = '')) then
    raise EParceriaPortalValidacao.Create(
      'Preencha Cidade e Estado da parceria antes de ativar o Portal do Parceiro');

  LProcIds := TList<Integer>.Create;
  LProfIds := TList<Integer>.Create;
  try
    if ADados.TryGetValue<TJSONArray>('procedimento_ids', LProcArr) then
    begin
      for I := 0 to LProcArr.Count - 1 do
      begin
        LItemId := StrToIntDef(Trim(LProcArr.Items[I].Value), 0);
        if LItemId <= 0 then
          raise EParceriaPortalValidacao.Create('Procedimento invalido na selecao');
        if LProcIds.IndexOf(LItemId) < 0 then
          LProcIds.Add(LItemId);
      end;
    end;

    if ADados.TryGetValue<TJSONArray>('profissional_ids', LProfArr) then
    begin
      for I := 0 to LProfArr.Count - 1 do
      begin
        LItemId := StrToIntDef(Trim(LProfArr.Items[I].Value), 0);
        if LItemId <= 0 then
          raise EParceriaPortalValidacao.Create('Profissional invalido na selecao');
        if LProfIds.IndexOf(LItemId) < 0 then
          LProfIds.Add(LItemId);
      end;
    end;

    LQuery := TDatabase.Query;
    for I := 0 to LProcIds.Count - 1 do
    begin
      LQuery.Clear;
      LQuery.Add('SELECT COUNT(*) FROM PROCEDIMENTOS WHERE PRO_ID = :ID AND PRO_ATIVO = 1');
      LQuery.AddParam('ID', LProcIds[I]);
      LQuery.Open;
      if LQuery.DataSet.Fields[0].AsInteger = 0 then
        raise EParceriaPortalValidacao.Create('Um ou mais procedimentos selecionados estao inativos ou nao existem');
    end;

    for I := 0 to LProfIds.Count - 1 do
    begin
      LQuery.Clear;
      LQuery.Add('SELECT COUNT(*) FROM FUNCIONARIOS WHERE FUN_CODIGO = :ID ');
      LQuery.Add('AND UPPER(TRIM(COALESCE(FUN_ESTADO, ''''))) = ''ATIVO'' AND COALESCE(FUN_ATENDE, 0) = 1');
      LQuery.AddParam('ID', LProfIds[I]);
      LQuery.Open;
      if LQuery.DataSet.Fields[0].AsInteger = 0 then
        raise EParceriaPortalValidacao.Create('Um ou mais profissionais selecionados estao inativos ou nao atendem');
    end;

    LQuery.Clear;
    LQuery.Add('SELECT FIRST 1 PCO_ID FROM PARCERIA_CONFIG WHERE PCO_PARCERIA_ID = :PARCERIA_ID');
    LQuery.AddParam('PARCERIA_ID', AParceriaId);
    LQuery.Open;
    if LQuery.DataSet.IsEmpty then
      LConfigId := 0
    else
      LConfigId := LQuery.DataSet.FieldByName('PCO_ID').AsInteger;

    LConfigModel := TModelParceriaConfig.Create(TDatabase.Connection);
    try
      if LConfigId > 0 then
        LConfigModel.BuscaDadosTabela(LConfigId)
      else
      begin
        LConfigModel.Id := LConfigModel.GeraCodigo('PCO_ID');
        LConfigModel.ParceriaId := AParceriaId;
      end;
      LConfigModel.PortalAtivo := Ord(LPortalAtivo);
      LConfigModel.PodeEditar := Ord(LPodeEditar);
      LConfigModel.PodeCancelar := Ord(LPodeCancelar);
      LConfigModel.VerAgendamentos := Ord(LVerAgendamentos);
      LConfigModel.VerRelatorios := Ord(LVerRelatorios);
      LConfigModel.AtualizadoPor := AUsuarioId;
      LConfigModel.AtualizadoEm := TConstants.AgoraClinica;
      LConfigModel.SalvaNoBanco(1);
    finally
      LConfigModel.Free;
    end;

    if ADados.GetValue('procedimento_ids') <> nil then
    begin
      LQuery.Clear;
      LQuery.Add('DELETE FROM PARCERIA_PROCEDIMENTOS WHERE PPR_PARCERIA_ID = :PARCERIA_ID');
      LQuery.AddParam('PARCERIA_ID', AParceriaId);
      LQuery.ExecSQL;

      for I := 0 to LProcIds.Count - 1 do
      begin
        LProcModel := TModelParceriaProcedimento.Create(TDatabase.Connection);
        try
          LProcModel.Id := LProcModel.GeraCodigo('PPR_ID');
          LProcModel.ParceriaId := AParceriaId;
          LProcModel.ProcedimentoId := LProcIds[I];
          LProcModel.SalvaNoBanco(1);
        finally
          LProcModel.Free;
        end;
      end;
    end;

    if ADados.GetValue('profissional_ids') <> nil then
    begin
      LQuery.Clear;
      LQuery.Add('DELETE FROM PARCERIA_PROFISSIONAIS WHERE PPF_PARCERIA_ID = :PARCERIA_ID');
      LQuery.AddParam('PARCERIA_ID', AParceriaId);
      LQuery.ExecSQL;

      for I := 0 to LProfIds.Count - 1 do
      begin
        LProfModel := TModelParceriaProfissional.Create(TDatabase.Connection);
        try
          LProfModel.Id := LProfModel.GeraCodigo('PPF_ID');
          LProfModel.ParceriaId := AParceriaId;
          LProfModel.ProfissionalId := LProfIds[I];
          LProfModel.SalvaNoBanco(1);
        finally
          LProfModel.Free;
        end;
      end;
    end;

    Result := ObterConfigPortal(AParceriaId);
  finally
    LProcIds.Free;
    LProfIds.Free;
  end;
end;

class function TParceriaPortalAdminService.ListarUsuarios(AParceriaId: Integer): TJSONArray;
var
  LCidade, LUf: string;
  LQuery: iQuery;
begin
  GarantirParceriaExiste(AParceriaId, LCidade, LUf);
  Result := TJSONArray.Create;
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PUS_ID, PUS_PARCERIA_ID, PUS_NOME, PUS_LOGIN, PUS_ATIVO, ');
  LQuery.Add('PUS_CRIADO_EM, PUS_ULTIMO_LOGIN_EM ');
  LQuery.Add('FROM PARCERIA_USUARIOS WHERE PUS_PARCERIA_ID = :PARCERIA_ID ');
  LQuery.Add('ORDER BY PUS_NOME');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    Result.AddElement(UsuarioParceriaJson(LQuery.DataSet));
    LQuery.DataSet.Next;
  end;
end;

class function TParceriaPortalAdminService.CriarUsuario(AParceriaId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LCidade, LUf, LNome, LLogin, LSenha, LConfirmacao: string;
  LQuery: iQuery;
  LModel: TModelParceriaUsuario;
begin
  if not Assigned(ADados) then
    raise EParceriaPortalValidacao.Create('Payload invalido');

  GarantirParceriaExiste(AParceriaId, LCidade, LUf);

  LNome := TextoJSON(ADados, 'nome');
  if LNome = '' then
    raise EParceriaPortalValidacao.Create('Nome do usuario e obrigatorio');
  if Length(LNome) > 120 then
    raise EParceriaPortalValidacao.Create('Nome deve possuir no maximo 120 caracteres');

  LLogin := NormalizarLoginParceiro(TextoJSON(ADados, 'login'));
  LSenha := ADados.GetValue<string>('senha', '');
  LConfirmacao := ADados.GetValue<string>('confirmacao_senha', '');
  ValidarSenhaParceiro(LSenha, LConfirmacao);

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM PARCERIA_USUARIOS WHERE UPPER(TRIM(PUS_LOGIN)) = UPPER(:LOGIN)');
  LQuery.AddParam('LOGIN', LLogin);
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger > 0 then
    raise EParceriaPortalValidacao.Create('Ja existe um usuario de portal com este login');

  LModel := TModelParceriaUsuario.Create(TDatabase.Connection);
  try
    LModel.Id := LModel.GeraCodigo('PUS_ID');
    LModel.ParceriaId := AParceriaId;
    LModel.NomeUsuario := LNome;
    LModel.Login := LLogin;
    LModel.Senha := TSecurityPassword.HashSenha(LSenha);
    LModel.Ativo := 1;
    LModel.CriadoEm := TConstants.AgoraClinica;
    LModel.SalvaNoBanco(1);

    LQuery.Clear;
    LQuery.Add('SELECT PUS_ID, PUS_PARCERIA_ID, PUS_NOME, PUS_LOGIN, PUS_ATIVO, ');
    LQuery.Add('PUS_CRIADO_EM, PUS_ULTIMO_LOGIN_EM ');
    LQuery.Add('FROM PARCERIA_USUARIOS WHERE PUS_ID = :ID');
    LQuery.AddParam('ID', LModel.Id);
    LQuery.Open;
    Result := UsuarioParceriaJson(LQuery.DataSet);
  finally
    LModel.Free;
  end;
end;

class function TParceriaPortalAdminService.AtualizarUsuario(AParceriaId,
  AUsuarioId: Integer; const ADados: TJSONObject): TJSONObject;
var
  LCidade, LUf, LNome, LLogin: string;
  LQuery: iQuery;
  LModel: TModelParceriaUsuario;
begin
  if (AUsuarioId <= 0) or (not Assigned(ADados)) then
    raise EParceriaPortalValidacao.Create('Dados invalidos');

  GarantirParceriaExiste(AParceriaId, LCidade, LUf);

  LNome := TextoJSON(ADados, 'nome');
  if LNome = '' then
    raise EParceriaPortalValidacao.Create('Nome do usuario e obrigatorio');
  if Length(LNome) > 120 then
    raise EParceriaPortalValidacao.Create('Nome deve possuir no maximo 120 caracteres');

  LLogin := NormalizarLoginParceiro(TextoJSON(ADados, 'login'));

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM PARCERIA_USUARIOS ');
  LQuery.Add('WHERE UPPER(TRIM(PUS_LOGIN)) = UPPER(:LOGIN) AND PUS_ID <> :ID');
  LQuery.AddParam('LOGIN', LLogin);
  LQuery.AddParam('ID', AUsuarioId);
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger > 0 then
    raise EParceriaPortalValidacao.Create('Ja existe um usuario de portal com este login');

  LModel := TModelParceriaUsuario.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AUsuarioId);
    if (LModel.Id <= 0) or (LModel.ParceriaId <> AParceriaId) then
      raise EParceriaPortalNaoEncontrado.Create('Usuario do parceiro nao encontrado');

    LModel.NomeUsuario := LNome;
    LModel.Login := LLogin;
    LModel.SalvaNoBanco(1);

    LQuery.Clear;
    LQuery.Add('SELECT PUS_ID, PUS_PARCERIA_ID, PUS_NOME, PUS_LOGIN, PUS_ATIVO, ');
    LQuery.Add('PUS_CRIADO_EM, PUS_ULTIMO_LOGIN_EM ');
    LQuery.Add('FROM PARCERIA_USUARIOS WHERE PUS_ID = :ID');
    LQuery.AddParam('ID', AUsuarioId);
    LQuery.Open;
    Result := UsuarioParceriaJson(LQuery.DataSet);
  finally
    LModel.Free;
  end;
end;

class function TParceriaPortalAdminService.DefinirUsuarioAtivo(AParceriaId,
  AUsuarioId: Integer; AAtivo: Boolean): TJSONObject;
var
  LCidade, LUf: string;
  LQuery: iQuery;
  LModel: TModelParceriaUsuario;
begin
  if AUsuarioId <= 0 then
    raise EParceriaPortalValidacao.Create('Usuario invalido');

  GarantirParceriaExiste(AParceriaId, LCidade, LUf);

  LModel := TModelParceriaUsuario.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AUsuarioId);
    if (LModel.Id <= 0) or (LModel.ParceriaId <> AParceriaId) then
      raise EParceriaPortalNaoEncontrado.Create('Usuario do parceiro nao encontrado');

    LModel.Ativo := Ord(AAtivo);
    LModel.SalvaNoBanco(1);

    LQuery := TDatabase.Query;
    LQuery.Clear;
    LQuery.Add('SELECT PUS_ID, PUS_PARCERIA_ID, PUS_NOME, PUS_LOGIN, PUS_ATIVO, ');
    LQuery.Add('PUS_CRIADO_EM, PUS_ULTIMO_LOGIN_EM ');
    LQuery.Add('FROM PARCERIA_USUARIOS WHERE PUS_ID = :ID');
    LQuery.AddParam('ID', AUsuarioId);
    LQuery.Open;
    Result := UsuarioParceriaJson(LQuery.DataSet);
  finally
    LModel.Free;
  end;
end;

class procedure TParceriaPortalAdminService.RedefinirSenhaUsuario(AParceriaId,
  AUsuarioId: Integer; const ADados: TJSONObject);
var
  LCidade, LUf, LSenha, LConfirmacao: string;
  LModel: TModelParceriaUsuario;
begin
  if (AUsuarioId <= 0) or (not Assigned(ADados)) then
    raise EParceriaPortalValidacao.Create('Dados invalidos');

  GarantirParceriaExiste(AParceriaId, LCidade, LUf);

  LSenha := ADados.GetValue<string>('senha', '');
  LConfirmacao := ADados.GetValue<string>('confirmacao_senha', '');
  ValidarSenhaParceiro(LSenha, LConfirmacao);

  LModel := TModelParceriaUsuario.Create(TDatabase.Connection);
  try
    LModel.BuscaDadosTabela(AUsuarioId);
    if (LModel.Id <= 0) or (LModel.ParceriaId <> AParceriaId) then
      raise EParceriaPortalNaoEncontrado.Create('Usuario do parceiro nao encontrado');

    LModel.Senha := TSecurityPassword.HashSenha(LSenha);
    LModel.SalvaNoBanco(1);
  finally
    LModel.Free;
  end;
end;

end.
