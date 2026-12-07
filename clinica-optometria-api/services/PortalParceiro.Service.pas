unit PortalParceiro.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EPortalParceiroValidacao = class(Exception);
  EPortalParceiroNaoEncontrado = class(Exception);
  EPortalParceiroNaoAutorizado = class(Exception);
  EPortalParceiroProibido = class(Exception);
  EPortalParceiroConflito = class(Exception);

  TPortalParceiroService = class
  public
    class function Login(const ALogin, ASenha: string): TJSONObject;
    class function ObterSessao(AUsuarioId, AParceriaId: Integer): TJSONObject;
    class function ListarNotificacoes(AParceriaId: Integer): TJSONObject;
    class procedure MarcarNotificacaoCiente(AParceriaId, AUsuarioId, ANotificacaoId: Integer);
    class procedure MarcarTodasNotificacoesCiente(AParceriaId, AUsuarioId: Integer);
    class function ListarDatasDisponiveis(AParceriaId, AProfissionalId, AProcedimentoId: Integer;
      const AMes: string): TJSONArray;
    class function ListarHorarios(AParceriaId, AProfissionalId, AProcedimentoId: Integer;
      const AData: string): TJSONObject;
    class function BuscarPacientePorCPF(const ACpf: string): TJSONObject;
    class function CadastrarPaciente(AParceriaId: Integer; const ADados: TJSONObject): TJSONObject;
    class function CriarAgendamento(AParceriaId, AParceiroUsuarioId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function ObterAgendamento(AParceriaId, AAgendamentoId: Integer): TJSONObject;
    class function ListarAgendamentos(AParceriaId: Integer; const AInicio, AFim,
      AStatus, ABusca: string; APacienteId: Integer = 0): TJSONArray;
    class function AtualizarAgendamento(AParceriaId, AAgendamentoId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function CancelarAgendamento(AParceriaId, AAgendamentoId: Integer;
      const ADados: TJSONObject): TJSONObject;
    class function ObterReceitaOculos(AParceriaId, AAgendamentoId: Integer): TJSONObject;
    class function ListarClientes(AParceriaId: Integer; const ABusca: string): TJSONArray;
    class function ObterRelatorios(AParceriaId: Integer; const AInicio, AFim,
      AStatus: string): TJSONObject;
  end;

implementation

uses
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  System.DateUtils,
  System.Generics.Collections,
  System.Math,
  System.StrUtils,
  System.Variants,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  UnitFunctions,
  Security.Password,
  JWT.Utils,
  Storage.Service,
  UnitPaciente.Model,
  UnitAgendamento.Model;

type
  TBlocoVisivel = record
    Id: Integer;
    HoraInicio: string;
    HoraFim: string;
    MinInicio: Integer;
    MinFim: Integer;
    Cidade: string;
    Uf: string;
    Exclusivo: Boolean;
  end;

  TPausaSlot = record
    DisponibilidadeId: Integer;
    MinInicio: Integer;
    MinFim: Integer;
    Motivo: string;
  end;

  TAgdSlot = record
    Id: Integer;
    MinInicio: Integer;
    MinFim: Integer;
    HoraInicio: string;
    HoraFim: string;
    ParceriaId: Integer;
    Status: string;
    Procedimento: string;
    PacienteNome: string;
  end;

function TextoJSON(const ADados: TJSONObject; const AChave: string): string;
begin
  if Assigned(ADados) then
    Result := Trim(ADados.GetValue<string>(AChave, ''))
  else
    Result := '';
end;

function InteiroJSON(const ADados: TJSONObject; const AChave: string;
  APadrao: Integer = 0): Integer;
var
  LVal: string;
begin
  LVal := TextoJSON(ADados, AChave);
  if LVal = '' then
    Result := APadrao
  else
    Result := StrToIntDef(LVal, APadrao);
end;

function HoraParaMinutos(const AHora: string): Integer;
var
  LTexto: string;
  LHora, LMin: Integer;
begin
  LTexto := Trim(AHora);
  if (Length(LTexto) <> 5) or (LTexto[3] <> ':') then
    raise EPortalParceiroValidacao.Create('Horario invalido. Use formato HH:MM');
  LHora := StrToIntDef(Copy(LTexto, 1, 2), -1);
  LMin := StrToIntDef(Copy(LTexto, 4, 2), -1);
  if (LHora < 0) or (LHora > 23) or (LMin < 0) or (LMin > 59) then
    raise EPortalParceiroValidacao.Create('Horario invalido');
  Result := (LHora * 60) + LMin;
end;

function MinutosParaHHMM(AMinutos: Integer): string;
begin
  Result := Format('%.2d:%.2d', [AMinutos div 60, AMinutos mod 60]);
end;

function ParseDataISO(const AData: string): TDate;
var
  LTexto: string;
  LAno, LMes, LDia: Integer;
  LTemp: TDateTime;
begin
  LTexto := Copy(Trim(AData), 1, 10);
  if (Length(LTexto) <> 10) or (LTexto[5] <> '-') or (LTexto[8] <> '-') then
    raise EPortalParceiroValidacao.Create('Data invalida. Use formato YYYY-MM-DD');
  LAno := StrToIntDef(Copy(LTexto, 1, 4), 0);
  LMes := StrToIntDef(Copy(LTexto, 6, 2), 0);
  LDia := StrToIntDef(Copy(LTexto, 9, 2), 0);
  if not TryEncodeDate(LAno, LMes, LDia, LTemp) then
    raise EPortalParceiroValidacao.Create('Data invalida');
  Result := DateOf(LTemp);
end;

function FormatarCPF(const ADigitos: string): string;
begin
  if Length(ADigitos) = 11 then
    Result := Copy(ADigitos, 1, 3) + '.' + Copy(ADigitos, 4, 3) + '.' +
      Copy(ADigitos, 7, 3) + '-' + Copy(ADigitos, 10, 2)
  else
    Result := ADigitos;
end;

function PacientePortalJson(ADataSet: TDataSet): TJSONObject;
var
  LId: Integer;
  LFoto: string;
  LDtNasc: TDateTime;
begin
  LId := ADataSet.FieldByName('PAC_ID').AsInteger;
  LFoto := Trim(ADataSet.FieldByName('PAC_FOTO').AsString);

  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(LId));
  Result.AddPair('nome', Trim(ADataSet.FieldByName('PAC_NOME').AsString));
  Result.AddPair('cpf', FormatarCPF(SomenteNumeros(ADataSet.FieldByName('PAC_CPF').AsString)));
  if not ADataSet.FieldByName('PAC_DATA_NASCIMENTO').IsNull then
  begin
    LDtNasc := ADataSet.FieldByName('PAC_DATA_NASCIMENTO').AsDateTime;
    if LDtNasc > 0 then
      Result.AddPair('data_nascimento', FormatDateTime('yyyy-mm-dd', LDtNasc))
    else
      Result.AddPair('data_nascimento', '');
  end
  else
    Result.AddPair('data_nascimento', '');
  Result.AddPair('celular', Trim(ADataSet.FieldByName('PAC_CELULAR').AsString));
  Result.AddPair('email', Trim(ADataSet.FieldByName('PAC_EMAIL').AsString));
  Result.AddPair('tem_foto', TJSONBool.Create(LFoto <> ''));
  if LFoto <> '' then
    Result.AddPair('foto_url', Format('/v1/pacientes/%d/foto', [LId]))
  else
    Result.AddPair('foto_url', '');
end;

procedure ValidarProfissionalEProcedimentoPermitidos(AParceriaId, AProfissionalId,
  AProcedimentoId: Integer; out AProfNome, AProcNome: string; out ADuracaoMinutos: Integer);
var
  LQuery: iQuery;
begin
  if AProfissionalId <= 0 then
    raise EPortalParceiroValidacao.Create('Profissional e obrigatorio');
  if AProcedimentoId <= 0 then
    raise EPortalParceiroValidacao.Create('Procedimento e obrigatorio');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 F.FUN_NOME ');
  LQuery.Add('FROM PARCERIA_PROFISSIONAIS PPF ');
  LQuery.Add('JOIN FUNCIONARIOS F ON F.FUN_CODIGO = PPF.PPF_PROFISSIONAL_ID ');
  LQuery.Add('WHERE PPF.PPF_PARCERIA_ID = :PARCERIA_ID ');
  LQuery.Add('  AND PPF.PPF_PROFISSIONAL_ID = :PROF_ID ');
  LQuery.Add('  AND UPPER(TRIM(COALESCE(F.FUN_ESTADO, ''''))) = ''ATIVO'' ');
  LQuery.Add('  AND COALESCE(F.FUN_ATENDE, 0) = 1');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.AddParam('PROF_ID', AProfissionalId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroProibido.Create('Profissional nao habilitado para esta parceria');
  AProfNome := Trim(LQuery.DataSet.FieldByName('FUN_NOME').AsString);

  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PR.PRO_NOME, PR.PRO_DURACAO_MINUTOS ');
  LQuery.Add('FROM PARCERIA_PROCEDIMENTOS PPR ');
  LQuery.Add('JOIN PROCEDIMENTOS PR ON PR.PRO_ID = PPR.PPR_PROCEDIMENTO_ID ');
  LQuery.Add('WHERE PPR.PPR_PARCERIA_ID = :PARCERIA_ID ');
  LQuery.Add('  AND PPR.PPR_PROCEDIMENTO_ID = :PROC_ID ');
  LQuery.Add('  AND PR.PRO_ATIVO = 1');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.AddParam('PROC_ID', AProcedimentoId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroProibido.Create('Procedimento nao habilitado para esta parceria');
  AProcNome := Trim(LQuery.DataSet.FieldByName('PRO_NOME').AsString);
  ADuracaoMinutos := Max(5, LQuery.DataSet.FieldByName('PRO_DURACAO_MINUTOS').AsInteger);
end;

procedure ObterLocalizacaoParceria(AParceriaId: Integer; out ACidadeNorm, AUf: string);
var
  LQuery: iQuery;
begin
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PAR_CIDADE, PAR_CIDADE_NORM, PAR_UF FROM PARCERIAS WHERE PAR_ID = :ID');
  LQuery.AddParam('ID', AParceriaId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoEncontrado.Create('Parceria nao encontrada');

  ACidadeNorm := Trim(LQuery.DataSet.FieldByName('PAR_CIDADE_NORM').AsString);
  if ACidadeNorm = '' then
    ACidadeNorm := NormalizarTextoBusca(LQuery.DataSet.FieldByName('PAR_CIDADE').AsString);
  AUf := UpperCase(Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString));
end;

procedure CarregarDadosDiaParaSlots(AParceriaId, AProfissionalId: Integer;
  AData: TDate; const ACidadeNorm, AUf: string;
  ABlocos: TList<TBlocoVisivel>; APausas: TList<TPausaSlot>; AAgendamentos: TList<TAgdSlot>);
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LBloco: TBlocoVisivel;
  LPausa: TPausaSlot;
  LAgd: TAgdSlot;
  LIniDt, LFimDt, LAgdIni, LAgdFim: TDateTime;
  LBlocosIds: string;
  I: Integer;
begin
  ABlocos.Clear;
  APausas.Clear;
  AAgendamentos.Clear;

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LQuery.SQL.Text :=
        'SELECT ADI_ID, ADI_HORA_INICIO, ADI_HORA_FIM, ADI_CIDADE, ADI_UF, COALESCE(ADI_PARCERIA_ID, 0) AS ADI_PARCERIA_ID ' +
        'FROM AGENDA_DISPONIBILIDADE ' +
        'WHERE ADI_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND ADI_DATA = :DATA ' +
        '  AND LOWER(TRIM(ADI_STATUS)) = ''aberta'' ' +
        '  AND (ADI_PARCERIA_ID = :PARCERIA_ID OR ' +
        '       (COALESCE(ADI_PARCERIA_ID, 0) = 0 AND UPPER(TRIM(ADI_CIDADE_NORM)) = UPPER(TRIM(:CIDADE_NORM)) ' +
        '        AND UPPER(TRIM(ADI_UF)) = UPPER(TRIM(:UF)))) ' +
        'ORDER BY ADI_HORA_INICIO, ADI_ID';
      LQuery.ParamByName('PROF_ID').AsInteger := AProfissionalId;
      LQuery.ParamByName('DATA').AsDate := AData;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;
      LQuery.ParamByName('CIDADE_NORM').AsString := ACidadeNorm;
      LQuery.ParamByName('UF').AsString := AUf;
      LQuery.Open;

      while not LQuery.Eof do
      begin
        LBloco.Id := LQuery.FieldByName('ADI_ID').AsInteger;
        LBloco.HoraInicio := Trim(LQuery.FieldByName('ADI_HORA_INICIO').AsString);
        LBloco.HoraFim := Trim(LQuery.FieldByName('ADI_HORA_FIM').AsString);
        LBloco.MinInicio := HoraParaMinutos(LBloco.HoraInicio);
        LBloco.MinFim := HoraParaMinutos(LBloco.HoraFim);
        LBloco.Cidade := Trim(LQuery.FieldByName('ADI_CIDADE').AsString);
        LBloco.Uf := Trim(LQuery.FieldByName('ADI_UF').AsString);
        LBloco.Exclusivo := LQuery.FieldByName('ADI_PARCERIA_ID').AsInteger > 0;
        ABlocos.Add(LBloco);
        LQuery.Next;
      end;

      if ABlocos.Count = 0 then
        Exit;

      LBlocosIds := '';
      for I := 0 to ABlocos.Count - 1 do
      begin
        if I > 0 then
          LBlocosIds := LBlocosIds + ',';
        LBlocosIds := LBlocosIds + IntToStr(ABlocos[I].Id);
      end;

      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT ADP_DISPONIBILIDADE_ID, ADP_HORA_INICIO, ADP_HORA_FIM, ADP_MOTIVO ' +
        'FROM AGENDA_DISPONIBILIDADE_PAUSAS ' +
        'WHERE ADP_ATIVO = 1 AND ADP_DISPONIBILIDADE_ID IN (' + LBlocosIds + ') ' +
        'ORDER BY ADP_HORA_INICIO';
      LQuery.Open;
      while not LQuery.Eof do
      begin
        LPausa.DisponibilidadeId := LQuery.FieldByName('ADP_DISPONIBILIDADE_ID').AsInteger;
        LPausa.MinInicio := HoraParaMinutos(Trim(LQuery.FieldByName('ADP_HORA_INICIO').AsString));
        LPausa.MinFim := HoraParaMinutos(Trim(LQuery.FieldByName('ADP_HORA_FIM').AsString));
        LPausa.Motivo := Trim(LQuery.FieldByName('ADP_MOTIVO').AsString);
        APausas.Add(LPausa);
        LQuery.Next;
      end;

      LIniDt := DateOf(AData);
      LFimDt := DateOf(AData) + EncodeTime(23, 59, 59, 999);
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT A.AGD_ID, A.AGD_INICIO, A.AGD_FIM, COALESCE(A.AGD_PARCERIA_ID, 0) AS AGD_PARCERIA_ID, ' +
        'A.AGD_STATUS, A.AGD_PROCEDIMENTO, P.PAC_NOME ' +
        'FROM AGENDAMENTOS A ' +
        'JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ' +
        'WHERE A.AGD_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND LOWER(TRIM(A.AGD_STATUS)) NOT IN (''cancelada'', ''faltou'', ''fila_espera'') ' +
        '  AND A.AGD_INICIO <= :FIM_DIA AND A.AGD_FIM >= :INI_DIA ' +
        'ORDER BY A.AGD_INICIO';
      LQuery.ParamByName('PROF_ID').AsInteger := AProfissionalId;
      LQuery.ParamByName('INI_DIA').AsDateTime := LIniDt;
      LQuery.ParamByName('FIM_DIA').AsDateTime := LFimDt;
      LQuery.Open;
      while not LQuery.Eof do
      begin
        LAgdIni := LQuery.FieldByName('AGD_INICIO').AsDateTime;
        LAgdFim := LQuery.FieldByName('AGD_FIM').AsDateTime;
        LAgd.Id := LQuery.FieldByName('AGD_ID').AsInteger;
        if DateOf(LAgdIni) < DateOf(AData) then
          LAgd.MinInicio := 0
        else
          LAgd.MinInicio := HourOf(LAgdIni) * 60 + MinuteOf(LAgdIni);
        if DateOf(LAgdFim) > DateOf(AData) then
          LAgd.MinFim := 24 * 60
        else
          LAgd.MinFim := HourOf(LAgdFim) * 60 + MinuteOf(LAgdFim);
        LAgd.HoraInicio := FormatDateTime('hh:nn', LAgdIni);
        LAgd.HoraFim := FormatDateTime('hh:nn', LAgdFim);
        LAgd.ParceriaId := LQuery.FieldByName('AGD_PARCERIA_ID').AsInteger;
        LAgd.Status := LowerCase(Trim(LQuery.FieldByName('AGD_STATUS').AsString));
        LAgd.Procedimento := Trim(LQuery.FieldByName('AGD_PROCEDIMENTO').AsString);
        LAgd.PacienteNome := Trim(LQuery.FieldByName('PAC_NOME').AsString);
        AAgendamentos.Add(LAgd);
        LQuery.Next;
      end;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

function ContarSlotsLivresDia(AParceriaId: Integer; ADuracaoMinutos: Integer;
  ABlocos: TList<TBlocoVisivel>; APausas: TList<TPausaSlot>;
  AAgendamentos: TList<TAgdSlot>): Integer;
var
  I, J, LSlotIni, LSlotFim: Integer;
  LBloco: TBlocoVisivel;
  LConflito: Boolean;
begin
  Result := 0;
  for I := 0 to ABlocos.Count - 1 do
  begin
    LBloco := ABlocos[I];
    LSlotIni := LBloco.MinInicio;
    while (LSlotIni + ADuracaoMinutos) <= LBloco.MinFim do
    begin
      LSlotFim := LSlotIni + ADuracaoMinutos;
      LConflito := False;

      for J := 0 to APausas.Count - 1 do
      begin
        if (APausas[J].DisponibilidadeId = LBloco.Id) and
           (LSlotIni < APausas[J].MinFim) and (LSlotFim > APausas[J].MinInicio) then
        begin
          LConflito := True;
          Break;
        end;
      end;

      if not LConflito then
      begin
        for J := 0 to AAgendamentos.Count - 1 do
        begin
          if (LSlotIni < AAgendamentos[J].MinFim) and (LSlotFim > AAgendamentos[J].MinInicio) then
          begin
            LConflito := True;
            Break;
          end;
        end;
      end;

      if not LConflito then
        Inc(Result);

      LSlotIni := LSlotFim;
    end;
  end;
end;

class function TPortalParceiroService.Login(const ALogin, ASenha: string): TJSONObject;
var
  LQuery, LUpdate: iQuery;
  LLogin, LSenhaGravada, LNovoHash, LToken: string;
  LUsuarioId, LParceriaId: Integer;
  LPrecisaRehash: Boolean;
begin
  LLogin := LowerCase(Trim(ALogin));
  if (LLogin = '') or (ASenha = '') then
    raise EPortalParceiroNaoAutorizado.Create('Informe login e senha');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PU.PUS_ID, PU.PUS_PARCERIA_ID, PU.PUS_LOGIN, PU.PUS_SENHA, PU.PUS_ATIVO, ');
  LQuery.Add('P.PAR_ATIVO, COALESCE(PC.PCO_PORTAL_ATIVO, 0) AS PCO_PORTAL_ATIVO ');
  LQuery.Add('FROM PARCERIA_USUARIOS PU ');
  LQuery.Add('JOIN PARCERIAS P ON P.PAR_ID = PU.PUS_PARCERIA_ID ');
  LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = P.PAR_ID ');
  LQuery.Add('WHERE UPPER(TRIM(PU.PUS_LOGIN)) = UPPER(:LOGIN)');
  LQuery.AddParam('LOGIN', LLogin);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoAutorizado.Create('Login ou senha invalidos');

  LSenhaGravada := Trim(LQuery.DataSet.FieldByName('PUS_SENHA').AsString);
  if not TSecurityPassword.VerificarSenha(ASenha, LSenhaGravada, LPrecisaRehash) then
    raise EPortalParceiroNaoAutorizado.Create('Login ou senha invalidos');

  if (LQuery.DataSet.FieldByName('PUS_ATIVO').AsInteger <> 1) or
     (LQuery.DataSet.FieldByName('PAR_ATIVO').AsInteger <> 1) or
     (LQuery.DataSet.FieldByName('PCO_PORTAL_ATIVO').AsInteger <> 1) then
    raise EPortalParceiroProibido.Create('Acesso ao portal inativo ou revogado. Contate a clinica.');

  LUsuarioId := LQuery.DataSet.FieldByName('PUS_ID').AsInteger;
  LParceriaId := LQuery.DataSet.FieldByName('PUS_PARCERIA_ID').AsInteger;
  LLogin := Trim(LQuery.DataSet.FieldByName('PUS_LOGIN').AsString);

  LUpdate := TDatabase.Query;
  if LPrecisaRehash then
  begin
    LNovoHash := TSecurityPassword.HashSenha(ASenha);
    LUpdate.Clear;
    LUpdate.Add('UPDATE PARCERIA_USUARIOS SET PUS_SENHA = :SENHA, PUS_ULTIMO_LOGIN_EM = :AGORA WHERE PUS_ID = :ID');
    LUpdate.AddParam('SENHA', LNovoHash);
  end
  else
  begin
    LUpdate.Clear;
    LUpdate.Add('UPDATE PARCERIA_USUARIOS SET PUS_ULTIMO_LOGIN_EM = :AGORA WHERE PUS_ID = :ID');
  end;
  LUpdate.AddParam('AGORA', TConstants.AgoraClinica);
  LUpdate.AddParam('ID', LUsuarioId);
  LUpdate.ExecSQL;

  LToken := TJWTUtils.GeneratePartnerToken(LUsuarioId, LParceriaId, LLogin);
  Result := TJSONObject.Create;
  Result.AddPair('token', LToken);
  Result.AddPair('sessao', ObterSessao(LUsuarioId, LParceriaId));
end;

class function TPortalParceiroService.ObterSessao(AUsuarioId, AParceriaId: Integer): TJSONObject;
var
  LQuery: iQuery;
  LUsuarioObj, LParceriaObj, LPermsObj, LItemObj: TJSONObject;
  LProfsArr, LProcsArr: TJSONArray;
  LPendentes: Integer;
begin
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PU.PUS_ID, PU.PUS_NOME, PU.PUS_LOGIN, ');
  LQuery.Add('P.PAR_ID, P.PAR_NOME, P.PAR_CIDADE, P.PAR_UF, ');
  LQuery.Add('COALESCE(PC.PCO_PODE_EDITAR, 0) AS PCO_PODE_EDITAR, ');
  LQuery.Add('COALESCE(PC.PCO_PODE_CANCELAR, 0) AS PCO_PODE_CANCELAR, ');
  LQuery.Add('COALESCE(PC.PCO_VER_AGENDAMENTOS, 0) AS PCO_VER_AGENDAMENTOS, ');
  LQuery.Add('COALESCE(PC.PCO_VER_RELATORIOS, 0) AS PCO_VER_RELATORIOS ');
  LQuery.Add('FROM PARCERIA_USUARIOS PU ');
  LQuery.Add('JOIN PARCERIAS P ON P.PAR_ID = PU.PUS_PARCERIA_ID ');
  LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = P.PAR_ID ');
  LQuery.Add('WHERE PU.PUS_ID = :USUARIO_ID AND PU.PUS_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('USUARIO_ID', AUsuarioId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoEncontrado.Create('Sessao de parceiro nao encontrada');

  LUsuarioObj := TJSONObject.Create;
  LUsuarioObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PUS_ID').AsInteger));
  LUsuarioObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PUS_NOME').AsString));
  LUsuarioObj.AddPair('login', Trim(LQuery.DataSet.FieldByName('PUS_LOGIN').AsString));

  LParceriaObj := TJSONObject.Create;
  LParceriaObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PAR_ID').AsInteger));
  LParceriaObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PAR_NOME').AsString));
  LParceriaObj.AddPair('cidade', Trim(LQuery.DataSet.FieldByName('PAR_CIDADE').AsString));
  LParceriaObj.AddPair('estado', Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString));

  LPermsObj := TJSONObject.Create;
  LPermsObj.AddPair('pode_editar', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_PODE_EDITAR').AsInteger = 1));
  LPermsObj.AddPair('pode_cancelar', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_PODE_CANCELAR').AsInteger = 1));
  LPermsObj.AddPair('ver_agendamentos', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_VER_AGENDAMENTOS').AsInteger = 1));
  LPermsObj.AddPair('ver_relatorios', TJSONBool.Create(LQuery.DataSet.FieldByName('PCO_VER_RELATORIOS').AsInteger = 1));

  LProfsArr := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT F.FUN_CODIGO, F.FUN_NOME ');
  LQuery.Add('FROM PARCERIA_PROFISSIONAIS PPF ');
  LQuery.Add('JOIN FUNCIONARIOS F ON F.FUN_CODIGO = PPF.PPF_PROFISSIONAL_ID ');
  LQuery.Add('WHERE PPF.PPF_PARCERIA_ID = :PARCERIA_ID ');
  LQuery.Add('  AND UPPER(TRIM(COALESCE(F.FUN_ESTADO, ''''))) = ''ATIVO'' ');
  LQuery.Add('  AND COALESCE(F.FUN_ATENDE, 0) = 1 ');
  LQuery.Add('ORDER BY F.FUN_NOME');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LItemObj := TJSONObject.Create;
    LItemObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('FUN_CODIGO').AsInteger));
    LItemObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('FUN_NOME').AsString));
    LProfsArr.AddElement(LItemObj);
    LQuery.DataSet.Next;
  end;

  LProcsArr := TJSONArray.Create;
  LQuery.Clear;
  LQuery.Add('SELECT PR.PRO_ID, PR.PRO_NOME, PR.PRO_DURACAO_MINUTOS ');
  LQuery.Add('FROM PARCERIA_PROCEDIMENTOS PPR ');
  LQuery.Add('JOIN PROCEDIMENTOS PR ON PR.PRO_ID = PPR.PPR_PROCEDIMENTO_ID ');
  LQuery.Add('WHERE PPR.PPR_PARCERIA_ID = :PARCERIA_ID AND PR.PRO_ATIVO = 1 ');
  LQuery.Add('ORDER BY PR.PRO_NOME');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LItemObj := TJSONObject.Create;
    LItemObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PRO_ID').AsInteger));
    LItemObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PRO_NOME').AsString));
    LItemObj.AddPair('duracao_minutos', TJSONNumber.Create(LQuery.DataSet.FieldByName('PRO_DURACAO_MINUTOS').AsInteger));
    LProcsArr.AddElement(LItemObj);
    LQuery.DataSet.Next;
  end;

  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM NOTIFICACOES_PARCEIRO ');
  LQuery.Add('WHERE NPA_PARCERIA_ID = :PARCERIA_ID AND NPA_LIDA_EM IS NULL');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;
  LPendentes := LQuery.DataSet.Fields[0].AsInteger;

  Result := TJSONObject.Create;
  Result.AddPair('usuario', LUsuarioObj);
  Result.AddPair('parceria', LParceriaObj);
  Result.AddPair('permissoes', LPermsObj);
  Result.AddPair('profissionais', LProfsArr);
  Result.AddPair('procedimentos', LProcsArr);
  Result.AddPair('alertas_criticos_pendentes', TJSONNumber.Create(LPendentes));
end;

class function TPortalParceiroService.ListarNotificacoes(AParceriaId: Integer): TJSONObject;
var
  LQuery: iQuery;
  LPendentes, LHistorico: TJSONArray;
  LItem, LClone: TJSONObject;
  LLida: Boolean;
begin
  LPendentes := TJSONArray.Create;
  LHistorico := TJSONArray.Create;

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 100 NPA_ID, NPA_TIPO, NPA_NIVEL, NPA_TITULO, NPA_MENSAGEM, ');
  LQuery.Add('NPA_AGENDAMENTO_ID, NPA_DISPONIBILIDADE_ID, NPA_CRIADA_EM, NPA_LIDA_EM, NPA_LIDA_POR_NOME ');
  LQuery.Add('FROM NOTIFICACOES_PARCEIRO ');
  LQuery.Add('WHERE NPA_PARCERIA_ID = :PARCERIA_ID ');
  LQuery.Add('ORDER BY NPA_CRIADA_EM DESC, NPA_ID DESC');
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;

  while not LQuery.DataSet.Eof do
  begin
    LLida := not LQuery.DataSet.FieldByName('NPA_LIDA_EM').IsNull;
    LItem := TJSONObject.Create;
    LItem.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('NPA_ID').AsInteger));
    LItem.AddPair('tipo', Trim(LQuery.DataSet.FieldByName('NPA_TIPO').AsString));
    LItem.AddPair('nivel', Trim(LQuery.DataSet.FieldByName('NPA_NIVEL').AsString));
    LItem.AddPair('titulo', Trim(LQuery.DataSet.FieldByName('NPA_TITULO').AsString));
    LItem.AddPair('mensagem', Trim(LQuery.DataSet.FieldByName('NPA_MENSAGEM').AsString));
    LItem.AddPair('agendamento_id', TJSONNumber.Create(LQuery.DataSet.FieldByName('NPA_AGENDAMENTO_ID').AsInteger));
    LItem.AddPair('disponibilidade_id', TJSONNumber.Create(LQuery.DataSet.FieldByName('NPA_DISPONIBILIDADE_ID').AsInteger));
    LItem.AddPair('criada_em', FormatClinicDateISO(LQuery.DataSet.FieldByName('NPA_CRIADA_EM').AsDateTime));
    LItem.AddPair('lida', TJSONBool.Create(LLida));
    if LLida then
    begin
      LItem.AddPair('lida_em', FormatClinicDateISO(LQuery.DataSet.FieldByName('NPA_LIDA_EM').AsDateTime));
      LItem.AddPair('lida_por_nome', Trim(LQuery.DataSet.FieldByName('NPA_LIDA_POR_NOME').AsString));
    end
    else
    begin
      LItem.AddPair('lida_em', TJSONNull.Create);
      LItem.AddPair('lida_por_nome', '');
      LClone := LItem.Clone as TJSONObject;
      LPendentes.AddElement(LClone);
    end;
    LHistorico.AddElement(LItem);
    LQuery.DataSet.Next;
  end;

  Result := TJSONObject.Create;
  Result.AddPair('total_pendentes', TJSONNumber.Create(LPendentes.Count));
  Result.AddPair('pendentes', LPendentes);
  Result.AddPair('historico', LHistorico);
end;

class procedure TPortalParceiroService.MarcarNotificacaoCiente(AParceriaId,
  AUsuarioId, ANotificacaoId: Integer);
var
  LQuery: iQuery;
  LNomeUsuario: string;
begin
  if ANotificacaoId <= 0 then
    raise EPortalParceiroValidacao.Create('Notificacao invalida');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PUS_NOME FROM PARCERIA_USUARIOS WHERE PUS_ID = :ID');
  LQuery.AddParam('ID', AUsuarioId);
  LQuery.Open;
  LNomeUsuario := Trim(LQuery.DataSet.FieldByName('PUS_NOME').AsString);

  LQuery.Clear;
  LQuery.Add('UPDATE NOTIFICACOES_PARCEIRO ');
  LQuery.Add('SET NPA_LIDA_EM = :AGORA, NPA_LIDA_POR_USUARIO_ID = :USU_ID, NPA_LIDA_POR_NOME = :USU_NOME ');
  LQuery.Add('WHERE NPA_ID = :ID AND NPA_PARCERIA_ID = :PARCERIA_ID AND NPA_LIDA_EM IS NULL');
  LQuery.AddParam('AGORA', TConstants.AgoraClinica);
  LQuery.AddParam('USU_ID', AUsuarioId);
  LQuery.AddParam('USU_NOME', LNomeUsuario);
  LQuery.AddParam('ID', ANotificacaoId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.ExecSQL;
end;

class procedure TPortalParceiroService.MarcarTodasNotificacoesCiente(AParceriaId,
  AUsuarioId: Integer);
var
  LQuery: iQuery;
  LNomeUsuario: string;
begin
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PUS_NOME FROM PARCERIA_USUARIOS WHERE PUS_ID = :ID');
  LQuery.AddParam('ID', AUsuarioId);
  LQuery.Open;
  LNomeUsuario := Trim(LQuery.DataSet.FieldByName('PUS_NOME').AsString);

  LQuery.Clear;
  LQuery.Add('UPDATE NOTIFICACOES_PARCEIRO ');
  LQuery.Add('SET NPA_LIDA_EM = :AGORA, NPA_LIDA_POR_USUARIO_ID = :USU_ID, NPA_LIDA_POR_NOME = :USU_NOME ');
  LQuery.Add('WHERE NPA_PARCERIA_ID = :PARCERIA_ID AND NPA_LIDA_EM IS NULL');
  LQuery.AddParam('AGORA', TConstants.AgoraClinica);
  LQuery.AddParam('USU_ID', AUsuarioId);
  LQuery.AddParam('USU_NOME', LNomeUsuario);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.ExecSQL;
end;

class function TPortalParceiroService.ListarDatasDisponiveis(AParceriaId, AProfissionalId,
  AProcedimentoId: Integer; const AMes: string): TJSONArray;
var
  LProfNome, LProcNome, LCidadeNorm, LUf, LMesLimpo: string;
  LDuracaoMinutos, LAno, LMesNum, I: Integer;
  LDataIni, LDataFim, LDataAtual, LHoje: TDate;
  LQuery: iQuery;
  LDatasDistintas: TList<TDate>;
  ABlocos: TList<TBlocoVisivel>;
  APausas: TList<TPausaSlot>;
  AAgendamentos: TList<TAgdSlot>;
  LLivres, J: Integer;
  LExclusivo: Boolean;
  LItem: TJSONObject;
begin
  ValidarProfissionalEProcedimentoPermitidos(
    AParceriaId, AProfissionalId, AProcedimentoId, LProfNome, LProcNome, LDuracaoMinutos);
  ObterLocalizacaoParceria(AParceriaId, LCidadeNorm, LUf);

  LMesLimpo := Trim(AMes);
  if LMesLimpo = '' then
  begin
    LHoje := DateOf(TConstants.AgoraClinica);
    LAno := YearOf(LHoje);
    LMesNum := MonthOf(LHoje);
  end
  else
  begin
    if (Length(LMesLimpo) <> 7) or (LMesLimpo[5] <> '-') then
      raise EPortalParceiroValidacao.Create('Parametro mes invalido. Use YYYY-MM');
    LAno := StrToIntDef(Copy(LMesLimpo, 1, 4), 0);
    LMesNum := StrToIntDef(Copy(LMesLimpo, 6, 2), 0);
    if (LAno < 2000) or (LMesNum < 1) or (LMesNum > 12) then
      raise EPortalParceiroValidacao.Create('Parametro mes invalido');
  end;

  LDataIni := EncodeDate(LAno, LMesNum, 1);
  LDataFim := EndOfAMonth(LAno, LMesNum);
  LHoje := DateOf(TConstants.AgoraClinica);

  LDatasDistintas := TList<TDate>.Create;
  ABlocos := TList<TBlocoVisivel>.Create;
  APausas := TList<TPausaSlot>.Create;
  AAgendamentos := TList<TAgdSlot>.Create;
  try
    LQuery := TDatabase.Query;
    LQuery.Clear;
    LQuery.Add('SELECT DISTINCT ADI_DATA FROM AGENDA_DISPONIBILIDADE ');
    LQuery.Add('WHERE ADI_PROFISSIONAL_ID = :PROF_ID ');
    LQuery.Add('  AND LOWER(TRIM(ADI_STATUS)) = ''aberta'' ');
    LQuery.Add('  AND ADI_DATA >= :DATA_INI AND ADI_DATA <= :DATA_FIM ');
    LQuery.Add('  AND (ADI_PARCERIA_ID = :PARCERIA_ID OR ');
    LQuery.Add('       (COALESCE(ADI_PARCERIA_ID, 0) = 0 AND UPPER(TRIM(ADI_CIDADE_NORM)) = UPPER(TRIM(:CIDADE_NORM)) ');
    LQuery.Add('        AND UPPER(TRIM(ADI_UF)) = UPPER(TRIM(:UF)))) ');
    LQuery.Add('ORDER BY ADI_DATA');
    LQuery.AddParam('PROF_ID', AProfissionalId);
    LQuery.AddParam('DATA_INI', VarFromDateTime(LDataIni));
    LQuery.AddParam('DATA_FIM', VarFromDateTime(LDataFim));
    LQuery.AddParam('PARCERIA_ID', AParceriaId);
    LQuery.AddParam('CIDADE_NORM', LCidadeNorm);
    LQuery.AddParam('UF', LUf);
    LQuery.Open;

    while not LQuery.DataSet.Eof do
    begin
      LDatasDistintas.Add(DateOf(LQuery.DataSet.FieldByName('ADI_DATA').AsDateTime));
      LQuery.DataSet.Next;
    end;

    Result := TJSONArray.Create;
    for I := 0 to LDatasDistintas.Count - 1 do
    begin
      LDataAtual := LDatasDistintas[I];
      CarregarDadosDiaParaSlots(
        AParceriaId, AProfissionalId, LDataAtual, LCidadeNorm, LUf, ABlocos, APausas, AAgendamentos);
      if ABlocos.Count = 0 then
        Continue;

      LLivres := ContarSlotsLivresDia(AParceriaId, LDuracaoMinutos, ABlocos, APausas, AAgendamentos);
      LExclusivo := False;
      for J := 0 to ABlocos.Count - 1 do
        if ABlocos[J].Exclusivo then
          LExclusivo := True;

      LItem := TJSONObject.Create;
      LItem.AddPair('data', FormatDateTime('yyyy-mm-dd', LDataAtual));
      LItem.AddPair('cidade', ABlocos[0].Cidade);
      LItem.AddPair('estado', ABlocos[0].Uf);
      LItem.AddPair('exclusivo', TJSONBool.Create(LExclusivo));
      LItem.AddPair('horarios_livres', TJSONNumber.Create(LLivres));
      LItem.AddPair('total_blocos', TJSONNumber.Create(ABlocos.Count));
      LItem.AddPair('passada', TJSONBool.Create(LDataAtual < LHoje));
      Result.AddElement(LItem);
    end;
  finally
    AAgendamentos.Free;
    APausas.Free;
    ABlocos.Free;
    LDatasDistintas.Free;
  end;
end;

class function TPortalParceiroService.ListarHorarios(AParceriaId, AProfissionalId,
  AProcedimentoId: Integer; const AData: string): TJSONObject;
var
  LProfNome, LProcNome, LCidadeNorm, LUf, LPausaMotivo: string;
  LDuracaoMinutos, I, J, LSlotIni, LSlotFim: Integer;
  LData: TDate;
  ABlocos: TList<TBlocoVisivel>;
  APausas: TList<TPausaSlot>;
  AAgendamentos: TList<TAgdSlot>;
  LBlocosArr, LSlotsArr: TJSONArray;
  LBlocoObj, LSlotObj, LAgdObj: TJSONObject;
  LBloco: TBlocoVisivel;
  LEmPausa, LMeuAgd, LOcupadoTerceiro: Boolean;
  LAgdEncontrado: TAgdSlot;
begin
  ValidarProfissionalEProcedimentoPermitidos(
    AParceriaId, AProfissionalId, AProcedimentoId, LProfNome, LProcNome, LDuracaoMinutos);
  ObterLocalizacaoParceria(AParceriaId, LCidadeNorm, LUf);
  LData := ParseDataISO(AData);

  ABlocos := TList<TBlocoVisivel>.Create;
  APausas := TList<TPausaSlot>.Create;
  AAgendamentos := TList<TAgdSlot>.Create;
  try
    CarregarDadosDiaParaSlots(
      AParceriaId, AProfissionalId, LData, LCidadeNorm, LUf, ABlocos, APausas, AAgendamentos);

    LBlocosArr := TJSONArray.Create;
    LSlotsArr := TJSONArray.Create;

    for I := 0 to ABlocos.Count - 1 do
    begin
      LBloco := ABlocos[I];
      LBlocoObj := TJSONObject.Create;
      LBlocoObj.AddPair('id', TJSONNumber.Create(LBloco.Id));
      LBlocoObj.AddPair('hora_inicio', LBloco.HoraInicio);
      LBlocoObj.AddPair('hora_fim', LBloco.HoraFim);
      LBlocoObj.AddPair('cidade', LBloco.Cidade);
      LBlocoObj.AddPair('estado', LBloco.Uf);
      LBlocoObj.AddPair('exclusivo', TJSONBool.Create(LBloco.Exclusivo));
      LBlocosArr.AddElement(LBlocoObj);

      LSlotIni := LBloco.MinInicio;
      while (LSlotIni + LDuracaoMinutos) <= LBloco.MinFim do
      begin
        LSlotFim := LSlotIni + LDuracaoMinutos;
        LEmPausa := False;
        LPausaMotivo := '';

        for J := 0 to APausas.Count - 1 do
        begin
          if (APausas[J].DisponibilidadeId = LBloco.Id) and
             (LSlotIni < APausas[J].MinFim) and (LSlotFim > APausas[J].MinInicio) then
          begin
            LEmPausa := True;
            LPausaMotivo := APausas[J].Motivo;
            Break;
          end;
        end;

        LSlotObj := TJSONObject.Create;
        LSlotObj.AddPair('disponibilidade_id', TJSONNumber.Create(LBloco.Id));
        LSlotObj.AddPair('hora_inicio', MinutosParaHHMM(LSlotIni));
        LSlotObj.AddPair('hora_fim', MinutosParaHHMM(LSlotFim));

        if LEmPausa then
        begin
          LSlotObj.AddPair('status', 'pausa');
          LSlotObj.AddPair('motivo', LPausaMotivo);
        end
        else
        begin
          LMeuAgd := False;
          LOcupadoTerceiro := False;
          for J := 0 to AAgendamentos.Count - 1 do
          begin
            if (LSlotIni < AAgendamentos[J].MinFim) and (LSlotFim > AAgendamentos[J].MinInicio) then
            begin
              if AAgendamentos[J].ParceriaId = AParceriaId then
              begin
                LMeuAgd := True;
                LAgdEncontrado := AAgendamentos[J];
                Break;
              end
              else
                LOcupadoTerceiro := True;
            end;
          end;

          if LMeuAgd then
          begin
            LSlotObj.AddPair('status', 'meu_agendamento');
            LAgdObj := TJSONObject.Create;
            LAgdObj.AddPair('id', TJSONNumber.Create(LAgdEncontrado.Id));
            LAgdObj.AddPair('paciente', LAgdEncontrado.PacienteNome);
            LAgdObj.AddPair('hora_inicio', LAgdEncontrado.HoraInicio);
            LAgdObj.AddPair('hora_fim', LAgdEncontrado.HoraFim);
            LAgdObj.AddPair('procedimento', LAgdEncontrado.Procedimento);
            LAgdObj.AddPair('status', LAgdEncontrado.Status);
            LSlotObj.AddPair('agendamento', LAgdObj);
          end
          else if LOcupadoTerceiro then
          begin
            // Ocupado por outro parceiro ou clinica: nao expor nenhum dado
            LSlotObj.AddPair('status', 'ocupado');
          end
          else
          begin
            LSlotObj.AddPair('status', 'livre');
          end;
        end;

        LSlotsArr.AddElement(LSlotObj);
        LSlotIni := LSlotFim;
      end;
    end;

    Result := TJSONObject.Create;
    Result.AddPair('data', FormatDateTime('yyyy-mm-dd', LData));
    Result.AddPair('profissional_id', TJSONNumber.Create(AProfissionalId));
    Result.AddPair('procedimento_id', TJSONNumber.Create(AProcedimentoId));
    Result.AddPair('duracao_minutos', TJSONNumber.Create(LDuracaoMinutos));
    Result.AddPair('blocos', LBlocosArr);
    Result.AddPair('slots', LSlotsArr);
  finally
    AAgendamentos.Free;
    APausas.Free;
    ABlocos.Free;
  end;
end;

class function TPortalParceiroService.BuscarPacientePorCPF(const ACpf: string): TJSONObject;
var
  LCpf: string;
  LQuery: iQuery;
begin
  LCpf := SomenteNumeros(ACpf);
  if not ValidarCPF(LCpf) then
    raise EPortalParceiroValidacao.Create('CPF invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PAC_ID, PAC_NOME, PAC_CPF, PAC_DATA_NASCIMENTO, ');
  LQuery.Add('PAC_CELULAR, PAC_EMAIL, PAC_FOTO, COALESCE(PAC_ATIVO, 1) AS PAC_ATIVO ');
  LQuery.Add('FROM PACIENTES ');
  LQuery.Add('WHERE REPLACE(REPLACE(REPLACE(TRIM(COALESCE(PAC_CPF, '''')), ''.'', ''''), ''-'', ''''), '' '', '''') = :CPF');
  LQuery.AddParam('CPF', LCpf);
  LQuery.Open;

  Result := TJSONObject.Create;
  if LQuery.DataSet.IsEmpty then
  begin
    Result.AddPair('encontrado', TJSONBool.Create(False));
    Exit;
  end;

  if LQuery.DataSet.FieldByName('PAC_ATIVO').AsInteger = 0 then
    raise EPortalParceiroValidacao.Create(
      'Este paciente esta inativo no cadastro da clinica. Entre em contato com a recepcao.');

  Result.AddPair('encontrado', TJSONBool.Create(True));
  Result.AddPair('somente_leitura', TJSONBool.Create(True));
  Result.AddPair('paciente', PacientePortalJson(LQuery.DataSet));
end;

class function TPortalParceiroService.CadastrarPaciente(AParceriaId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LCpf, LNome, LCelular, LDtNascStr, LEmail, LFotoRaw, LParNome, LMime, LCaminhoRelativo: string;
  LDtNasc: TDate;
  LQuery: iQuery;
  LPaciente: TModelPaciente;
begin
  if not Assigned(ADados) then
    raise EPortalParceiroValidacao.Create('Payload invalido');

  LCpf := SomenteNumeros(TextoJSON(ADados, 'cpf'));
  if not ValidarCPF(LCpf) then
    raise EPortalParceiroValidacao.Create('CPF obrigatorio ou invalido');

  LNome := TextoJSON(ADados, 'nome');
  if LNome = '' then
    raise EPortalParceiroValidacao.Create('Nome do paciente e obrigatorio');
  if Length(LNome) > 150 then
    raise EPortalParceiroValidacao.Create('Nome deve possuir no maximo 150 caracteres');

  LCelular := TextoJSON(ADados, 'celular');
  if LCelular = '' then
    raise EPortalParceiroValidacao.Create('Celular/WhatsApp e obrigatorio');
  if Length(LCelular) > 20 then
    raise EPortalParceiroValidacao.Create('Celular deve possuir no maximo 20 caracteres');

  LDtNascStr := TextoJSON(ADados, 'data_nascimento');
  if LDtNascStr = '' then
    raise EPortalParceiroValidacao.Create('Data de nascimento e obrigatoria');
  LDtNasc := ParseDataISO(LDtNascStr);

  LEmail := LowerCase(TextoJSON(ADados, 'email'));
  if Length(LEmail) > 150 then
    raise EPortalParceiroValidacao.Create('Email deve possuir no maximo 150 caracteres');
  if (LEmail <> '') and ((Pos('@', LEmail) <= 1) or
     (Pos('.', Copy(LEmail, Pos('@', LEmail) + 2, MaxInt)) = 0)) then
    raise EPortalParceiroValidacao.Create('Email invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 PAC_ID, PAC_NOME, PAC_CPF, PAC_DATA_NASCIMENTO, ');
  LQuery.Add('PAC_CELULAR, PAC_EMAIL, PAC_FOTO, COALESCE(PAC_ATIVO, 1) AS PAC_ATIVO ');
  LQuery.Add('FROM PACIENTES ');
  LQuery.Add('WHERE REPLACE(REPLACE(REPLACE(TRIM(COALESCE(PAC_CPF, '''')), ''.'', ''''), ''-'', ''''), '' '', '''') = :CPF');
  LQuery.AddParam('CPF', LCpf);
  LQuery.Open;

  if not LQuery.DataSet.IsEmpty then
  begin
    if LQuery.DataSet.FieldByName('PAC_ATIVO').AsInteger = 0 then
      raise EPortalParceiroValidacao.Create(
        'Este paciente esta inativo no cadastro da clinica. Entre em contato com a recepcao.');

    Result := TJSONObject.Create;
    Result.AddPair('ja_existia', TJSONBool.Create(True));
    Result.AddPair('somente_leitura', TJSONBool.Create(True));
    Result.AddPair('paciente', PacientePortalJson(LQuery.DataSet));
    Exit;
  end;

  LQuery.Clear;
  LQuery.Add('SELECT PAR_NOME FROM PARCERIAS WHERE PAR_ID = :ID');
  LQuery.AddParam('ID', AParceriaId);
  LQuery.Open;
  LParNome := Trim(LQuery.DataSet.FieldByName('PAR_NOME').AsString);

  LPaciente := TModelPaciente.Create(TDatabase.Connection);
  try
    LPaciente.Id := LPaciente.GeraCodigo('PAC_ID');
    LPaciente.Nome := LNome;
    LPaciente.Cpf := FormatarCPF(LCpf);
    LPaciente.Celular := LCelular;
    LPaciente.DataNascimento := LDtNasc;
    LPaciente.Email := LEmail;
    LPaciente.ComoConheceu := Copy('Parceria - ' + LParNome, 1, 100);
    LPaciente.Ativo := 1;
    LPaciente.DataCadastro := TConstants.AgoraClinica;

    LFotoRaw := TextoJSON(ADados, 'foto');
    if (LFotoRaw <> '') and (StartsText('data:image', LFotoRaw) or (Length(LFotoRaw) > 255)) then
    begin
      LMime := '';
      if TStorageService.SalvarFotoPacienteBase64(LPaciente.Id, LFotoRaw, LMime, LCaminhoRelativo) then
        LPaciente.Foto := LCaminhoRelativo;
    end;

    LPaciente.SalvaNoBanco(1);

    LQuery.Clear;
    LQuery.Add('SELECT PAC_ID, PAC_NOME, PAC_CPF, PAC_DATA_NASCIMENTO, ');
    LQuery.Add('PAC_CELULAR, PAC_EMAIL, PAC_FOTO FROM PACIENTES WHERE PAC_ID = :ID');
    LQuery.AddParam('ID', LPaciente.Id);
    LQuery.Open;

    Result := TJSONObject.Create;
    Result.AddPair('ja_existia', TJSONBool.Create(False));
    Result.AddPair('somente_leitura', TJSONBool.Create(True));
    Result.AddPair('paciente', PacientePortalJson(LQuery.DataSet));
  finally
    LPaciente.Free;
  end;
end;

class function TPortalParceiroService.CriarAgendamento(AParceriaId,
  AParceiroUsuarioId: Integer; const ADados: TJSONObject): TJSONObject;
var
  LPacienteId, LProfissionalId, LProcedimentoId, LDuracaoMinutos, LBlocoId: Integer;
  LMinIni, LMinFim: Integer;
  LProfNome, LProcNome, LCidadeNorm, LUf, LHoraIni, LHoraFim, LObservacao: string;
  LData: TDate;
  LInicio, LFim: TDateTime;
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LAgendamento: TModelAgendamento;
begin
  if not Assigned(ADados) then
    raise EPortalParceiroValidacao.Create('Payload invalido');

  LPacienteId := InteiroJSON(ADados, 'paciente_id', 0);
  LProfissionalId := InteiroJSON(ADados, 'profissional_id', 0);
  LProcedimentoId := InteiroJSON(ADados, 'procedimento_id', 0);
  LData := ParseDataISO(TextoJSON(ADados, 'data'));
  LHoraIni := TextoJSON(ADados, 'hora_inicio');
  LMinIni := HoraParaMinutos(LHoraIni);
  LObservacao := Copy(TextoJSON(ADados, 'observacao'), 1, 500);

  if LPacienteId <= 0 then
    raise EPortalParceiroValidacao.Create('Paciente e obrigatorio');

  ValidarProfissionalEProcedimentoPermitidos(
    AParceriaId, LProfissionalId, LProcedimentoId, LProfNome, LProcNome, LDuracaoMinutos);
  ObterLocalizacaoParceria(AParceriaId, LCidadeNorm, LUf);

  LMinFim := LMinIni + LDuracaoMinutos;
  if LMinFim > (23 * 60 + 59) then
    raise EPortalParceiroValidacao.Create('Horario de termino ultrapassa o limite do dia');

  LHoraIni := MinutosParaHHMM(LMinIni);
  LHoraFim := MinutosParaHHMM(LMinFim);
  LInicio := DateOf(LData) + EncodeTime(LMinIni div 60, LMinIni mod 60, 0, 0);
  LFim := DateOf(LData) + EncodeTime(LMinFim div 60, LMinFim mod 60, 0, 0);

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;

      // 1. Validar paciente ativo
      LQuery.SQL.Text := 'SELECT COALESCE(PAC_ATIVO, 1) AS PAC_ATIVO FROM PACIENTES WHERE PAC_ID = :ID';
      LQuery.ParamByName('ID').AsInteger := LPacienteId;
      LQuery.Open;
      if LQuery.IsEmpty or (LQuery.FieldByName('PAC_ATIVO').AsInteger = 0) then
        raise EPortalParceiroValidacao.Create('Paciente ativo nao encontrado');

      // 2. Validar bloco aberto compativel contendo [LHoraIni, LHoraFim]
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT FIRST 1 ADI_ID FROM AGENDA_DISPONIBILIDADE ' +
        'WHERE ADI_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND ADI_DATA = :DATA ' +
        '  AND LOWER(TRIM(ADI_STATUS)) = ''aberta'' ' +
        '  AND ADI_HORA_INICIO <= :INICIO AND ADI_HORA_FIM >= :FIM ' +
        '  AND (ADI_PARCERIA_ID = :PARCERIA_ID OR ' +
        '       (COALESCE(ADI_PARCERIA_ID, 0) = 0 AND UPPER(TRIM(ADI_CIDADE_NORM)) = UPPER(TRIM(:CIDADE_NORM)) ' +
        '        AND UPPER(TRIM(ADI_UF)) = UPPER(TRIM(:UF))))';
      LQuery.ParamByName('PROF_ID').AsInteger := LProfissionalId;
      LQuery.ParamByName('DATA').AsDate := LData;
      LQuery.ParamByName('INICIO').AsString := LHoraIni;
      LQuery.ParamByName('FIM').AsString := LHoraFim;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;
      LQuery.ParamByName('CIDADE_NORM').AsString := LCidadeNorm;
      LQuery.ParamByName('UF').AsString := LUf;
      LQuery.Open;
      if LQuery.IsEmpty then
        raise EPortalParceiroValidacao.Create(
          'Este horario nao pertence a um periodo aberto disponivel para sua otica.');
      LBlocoId := LQuery.FieldByName('ADI_ID').AsInteger;

      // 3. Validar ausencia de pausa
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT COUNT(*) AS TOTAL FROM AGENDA_DISPONIBILIDADE_PAUSAS ' +
        'WHERE ADP_DISPONIBILIDADE_ID = :ADI_ID AND ADP_ATIVO = 1 ' +
        '  AND (:INICIO < ADP_HORA_FIM AND :FIM > ADP_HORA_INICIO)';
      LQuery.ParamByName('ADI_ID').AsInteger := LBlocoId;
      LQuery.ParamByName('INICIO').AsString := LHoraIni;
      LQuery.ParamByName('FIM').AsString := LHoraFim;
      LQuery.Open;
      if LQuery.FieldByName('TOTAL').AsInteger > 0 then
        raise EPortalParceiroValidacao.Create('Este horario coincide com uma pausa da profissional.');

      // 4. Validar ausencia de conflito (409 em disputa simultanea)
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT COUNT(*) AS TOTAL FROM AGENDAMENTOS ' +
        'WHERE AGD_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND LOWER(TRIM(AGD_STATUS)) NOT IN (''cancelada'', ''faltou'', ''fila_espera'') ' +
        '  AND (:INICIO < AGD_FIM AND :FIM > AGD_INICIO)';
      LQuery.ParamByName('PROF_ID').AsInteger := LProfissionalId;
      LQuery.ParamByName('INICIO').AsDateTime := LInicio;
      LQuery.ParamByName('FIM').AsDateTime := LFim;
      LQuery.Open;
      if LQuery.FieldByName('TOTAL').AsInteger > 0 then
        raise EPortalParceiroConflito.Create(
          'Este horario acabou de ser ocupado. Atualize a grade e escolha outro horario.');
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;

  LAgendamento := TModelAgendamento.Create(TDatabase.Connection);
  try
    LAgendamento.Id := LAgendamento.GeraCodigo('AGD_ID');
    LAgendamento.PacienteId := LPacienteId;
    LAgendamento.ProfissionalId := LProfissionalId;
    LAgendamento.Profissional := LProfNome;
    LAgendamento.ProcedimentoId := LProcedimentoId;
    LAgendamento.Procedimento := LProcNome;
    LAgendamento.Inicio := LInicio;
    LAgendamento.Fim := LFim;
    LAgendamento.Status := 'agendada';
    LAgendamento.Prioridade := 'normal';
    LAgendamento.ParceriaId := AParceriaId;
    LAgendamento.DisponibilidadeId := LBlocoId;
    LAgendamento.Origem := 'portal_parceiro';
    LAgendamento.ParceiroUsuarioId := AParceiroUsuarioId;
    LAgendamento.Observacao := LObservacao;
    LAgendamento.CriadoEm := TConstants.AgoraClinica;
    LAgendamento.CriadoPor := 0;
    LAgendamento.SalvaNoBanco(1);

    Result := ObterAgendamento(AParceriaId, LAgendamento.Id);
  finally
    LAgendamento.Free;
  end;
end;

class function TPortalParceiroService.ObterAgendamento(AParceriaId,
  AAgendamentoId: Integer): TJSONObject;
var
  LQuery: iQuery;
  LPacienteObj: TJSONObject;
  LStatusAgd, LStatusCon: string;
  LConsultaId: Integer;
  LPodeEditarCfg, LPodeCancelarCfg, LStatusEditavel, LTemReceita: Boolean;
  LIni, LFim, LDtNasc: TDateTime;
begin
  if AAgendamentoId <= 0 then
    raise EPortalParceiroValidacao.Create('Agendamento invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 A.AGD_ID, A.AGD_PACIENTE_ID, A.AGD_PROFISSIONAL_ID, A.AGD_PROFISSIONAL, ');
  LQuery.Add('A.AGD_PROCEDIMENTO_ID, A.AGD_PROCEDIMENTO, A.AGD_INICIO, A.AGD_FIM, A.AGD_STATUS, ');
  LQuery.Add('A.AGD_OBSERVACAO, ');
  LQuery.Add('A.AGD_MOTIVO_CANCELAMENTO, ');
  LQuery.Add('COALESCE(A.AGD_ORIGEM, ''clinica'') AS AGD_ORIGEM, ');
  LQuery.Add('A.AGD_CRIADO_EM, P.PAC_NOME, P.PAC_CPF, P.PAC_CELULAR, P.PAC_DATA_NASCIMENTO, ');
  LQuery.Add('COALESCE(C.CON_ID, 0) AS CON_ID, COALESCE(C.CON_STATUS, '''') AS CON_STATUS, ');
  LQuery.Add('COALESCE(PC.PCO_PODE_EDITAR, 0) AS PCO_PODE_EDITAR, ');
  LQuery.Add('COALESCE(PC.PCO_PODE_CANCELAR, 0) AS PCO_PODE_CANCELAR ');
  LQuery.Add('FROM AGENDAMENTOS A ');
  LQuery.Add('JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ');
  LQuery.Add('LEFT JOIN CONSULTAS C ON C.CON_AGENDAMENTO_ID = A.AGD_ID ');
  LQuery.Add('LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = A.AGD_PARCERIA_ID ');
  LQuery.Add('WHERE A.AGD_ID = :ID AND A.AGD_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('ID', AAgendamentoId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoEncontrado.Create('Agendamento nao encontrado');

  LIni := LQuery.DataSet.FieldByName('AGD_INICIO').AsDateTime;
  LFim := LQuery.DataSet.FieldByName('AGD_FIM').AsDateTime;
  LStatusAgd := LowerCase(Trim(LQuery.DataSet.FieldByName('AGD_STATUS').AsString));
  LConsultaId := LQuery.DataSet.FieldByName('CON_ID').AsInteger;
  LStatusCon := LowerCase(Trim(LQuery.DataSet.FieldByName('CON_STATUS').AsString));
  LPodeEditarCfg := LQuery.DataSet.FieldByName('PCO_PODE_EDITAR').AsInteger = 1;
  LPodeCancelarCfg := LQuery.DataSet.FieldByName('PCO_PODE_CANCELAR').AsInteger = 1;
  LStatusEditavel := MatchText(LStatusAgd, ['agendada', 'confirmada']);

  LPacienteObj := TJSONObject.Create;
  LPacienteObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('AGD_PACIENTE_ID').AsInteger));
  LPacienteObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PAC_NOME').AsString));
  LPacienteObj.AddPair('cpf', FormatarCPF(SomenteNumeros(LQuery.DataSet.FieldByName('PAC_CPF').AsString)));
  LPacienteObj.AddPair('celular', Trim(LQuery.DataSet.FieldByName('PAC_CELULAR').AsString));
  if not LQuery.DataSet.FieldByName('PAC_DATA_NASCIMENTO').IsNull then
  begin
    LDtNasc := LQuery.DataSet.FieldByName('PAC_DATA_NASCIMENTO').AsDateTime;
    LPacienteObj.AddPair('data_nascimento', FormatDateTime('yyyy-mm-dd', LDtNasc));
  end
  else
    LPacienteObj.AddPair('data_nascimento', '');

  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('AGD_ID').AsInteger));
  Result.AddPair('profissional_id', TJSONNumber.Create(LQuery.DataSet.FieldByName('AGD_PROFISSIONAL_ID').AsInteger));
  Result.AddPair('profissional', Trim(LQuery.DataSet.FieldByName('AGD_PROFISSIONAL').AsString));
  Result.AddPair('procedimento_id', TJSONNumber.Create(LQuery.DataSet.FieldByName('AGD_PROCEDIMENTO_ID').AsInteger));
  Result.AddPair('procedimento', Trim(LQuery.DataSet.FieldByName('AGD_PROCEDIMENTO').AsString));
  Result.AddPair('data', FormatDateTime('yyyy-mm-dd', DateOf(LIni)));
  Result.AddPair('hora_inicio', FormatDateTime('hh:nn', LIni));
  Result.AddPair('hora_fim', FormatDateTime('hh:nn', LFim));
  Result.AddPair('inicio', FormatClinicDateISO(LIni));
  Result.AddPair('fim', FormatClinicDateISO(LFim));
  Result.AddPair('status', LStatusAgd);
  Result.AddPair('origem', LowerCase(Trim(LQuery.DataSet.FieldByName('AGD_ORIGEM').AsString)));
  Result.AddPair('observacao', Trim(LQuery.DataSet.FieldByName('AGD_OBSERVACAO').AsString));
  Result.AddPair('motivo_cancelamento', Trim(LQuery.DataSet.FieldByName('AGD_MOTIVO_CANCELAMENTO').AsString));
  Result.AddPair('consulta_id', TJSONNumber.Create(LConsultaId));
  Result.AddPair('pode_editar_agora', TJSONBool.Create(LPodeEditarCfg and LStatusEditavel));
  Result.AddPair('pode_cancelar_agora', TJSONBool.Create(LPodeCancelarCfg and LStatusEditavel));
  Result.AddPair('paciente', LPacienteObj);

  LTemReceita := False;
  if (LConsultaId > 0) and MatchText(LStatusCon, ['realizada', 'atendida']) then
  begin
    LQuery.Clear;
    LQuery.Add('SELECT COUNT(*) FROM PRESCRICOES WHERE REC_CONSULTA_ID = :CON_ID');
    LQuery.AddParam('CON_ID', LConsultaId);
    LQuery.Open;
    LTemReceita := LQuery.DataSet.Fields[0].AsInteger > 0;
  end;
  Result.AddPair('tem_receita_oculos', TJSONBool.Create(LTemReceita));
end;

function AgendamentoListRowToJson(ADataSet: TDataSet): TJSONObject;
var
  LPacienteObj: TJSONObject;
  LStatusAgd, LStatusCon: string;
  LConsultaId, LTotalReceitas: Integer;
  LPodeEditarCfg, LPodeCancelarCfg, LStatusEditavel, LTemReceita: Boolean;
  LIni, LFim, LDtNasc: TDateTime;
begin
  LIni := ADataSet.FieldByName('AGD_INICIO').AsDateTime;
  LFim := ADataSet.FieldByName('AGD_FIM').AsDateTime;
  LStatusAgd := LowerCase(Trim(ADataSet.FieldByName('AGD_STATUS').AsString));
  LConsultaId := ADataSet.FieldByName('CON_ID').AsInteger;
  LStatusCon := LowerCase(Trim(ADataSet.FieldByName('CON_STATUS').AsString));
  LTotalReceitas := ADataSet.FieldByName('TOTAL_RECEITAS').AsInteger;
  LPodeEditarCfg := ADataSet.FieldByName('PCO_PODE_EDITAR').AsInteger = 1;
  LPodeCancelarCfg := ADataSet.FieldByName('PCO_PODE_CANCELAR').AsInteger = 1;
  LStatusEditavel := MatchText(LStatusAgd, ['agendada', 'confirmada']);
  LTemReceita := (LConsultaId > 0) and MatchText(LStatusCon, ['realizada', 'atendida']) and (LTotalReceitas > 0);

  LPacienteObj := TJSONObject.Create;
  LPacienteObj.AddPair('id', TJSONNumber.Create(ADataSet.FieldByName('AGD_PACIENTE_ID').AsInteger));
  LPacienteObj.AddPair('nome', Trim(ADataSet.FieldByName('PAC_NOME').AsString));
  LPacienteObj.AddPair('cpf', FormatarCPF(SomenteNumeros(ADataSet.FieldByName('PAC_CPF').AsString)));
  LPacienteObj.AddPair('celular', Trim(ADataSet.FieldByName('PAC_CELULAR').AsString));
  if not ADataSet.FieldByName('PAC_DATA_NASCIMENTO').IsNull then
  begin
    LDtNasc := ADataSet.FieldByName('PAC_DATA_NASCIMENTO').AsDateTime;
    if LDtNasc > 0 then
      LPacienteObj.AddPair('data_nascimento', FormatDateTime('yyyy-mm-dd', LDtNasc))
    else
      LPacienteObj.AddPair('data_nascimento', '');
  end
  else
    LPacienteObj.AddPair('data_nascimento', '');

  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(ADataSet.FieldByName('AGD_ID').AsInteger));
  Result.AddPair('profissional_id', TJSONNumber.Create(ADataSet.FieldByName('AGD_PROFISSIONAL_ID').AsInteger));
  Result.AddPair('profissional', Trim(ADataSet.FieldByName('AGD_PROFISSIONAL').AsString));
  Result.AddPair('procedimento_id', TJSONNumber.Create(ADataSet.FieldByName('AGD_PROCEDIMENTO_ID').AsInteger));
  Result.AddPair('procedimento', Trim(ADataSet.FieldByName('AGD_PROCEDIMENTO').AsString));
  Result.AddPair('data', FormatDateTime('yyyy-mm-dd', DateOf(LIni)));
  Result.AddPair('hora_inicio', FormatDateTime('hh:nn', LIni));
  Result.AddPair('hora_fim', FormatDateTime('hh:nn', LFim));
  Result.AddPair('inicio', FormatClinicDateISO(LIni));
  Result.AddPair('fim', FormatClinicDateISO(LFim));
  Result.AddPair('status', LStatusAgd);
  Result.AddPair('origem', LowerCase(Trim(ADataSet.FieldByName('AGD_ORIGEM').AsString)));
  Result.AddPair('observacao', Trim(ADataSet.FieldByName('AGD_OBSERVACAO').AsString));
  Result.AddPair('motivo_cancelamento', Trim(ADataSet.FieldByName('AGD_MOTIVO_CANCELAMENTO').AsString));
  Result.AddPair('consulta_id', TJSONNumber.Create(LConsultaId));
  Result.AddPair('pode_editar_agora', TJSONBool.Create(LPodeEditarCfg and LStatusEditavel));
  Result.AddPair('pode_cancelar_agora', TJSONBool.Create(LPodeCancelarCfg and LStatusEditavel));
  Result.AddPair('tem_receita_oculos', TJSONBool.Create(LTemReceita));
  Result.AddPair('paciente', LPacienteObj);
end;

class function TPortalParceiroService.ListarAgendamentos(AParceriaId: Integer;
  const AInicio, AFim, AStatus, ABusca: string; APacienteId: Integer = 0): TJSONArray;
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LDataIni, LDataFim: TDateTime;
  LStatusFiltro, LBuscaTrim, LBuscaNum, LSql: string;
begin
  Result := TJSONArray.Create;
  LDataIni := 0;
  LDataFim := 0;
  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LSql :=
        'SELECT FIRST 300 A.AGD_ID, A.AGD_PACIENTE_ID, A.AGD_PROFISSIONAL_ID, A.AGD_PROFISSIONAL, ' +
        'A.AGD_PROCEDIMENTO_ID, A.AGD_PROCEDIMENTO, A.AGD_INICIO, A.AGD_FIM, A.AGD_STATUS, ' +
        'A.AGD_OBSERVACAO, ' +
        'A.AGD_MOTIVO_CANCELAMENTO, ' +
        'COALESCE(A.AGD_ORIGEM, ''clinica'') AS AGD_ORIGEM, ' +
        'P.PAC_NOME, P.PAC_CPF, P.PAC_CELULAR, P.PAC_DATA_NASCIMENTO, ' +
        'COALESCE(C.CON_ID, 0) AS CON_ID, COALESCE(C.CON_STATUS, '''') AS CON_STATUS, ' +
        'COALESCE(PC.PCO_PODE_EDITAR, 0) AS PCO_PODE_EDITAR, ' +
        'COALESCE(PC.PCO_PODE_CANCELAR, 0) AS PCO_PODE_CANCELAR, ' +
        'COALESCE((SELECT COUNT(*) FROM PRESCRICOES R WHERE R.REC_CONSULTA_ID = C.CON_ID), 0) AS TOTAL_RECEITAS ' +
        'FROM AGENDAMENTOS A ' +
        'JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ' +
        'LEFT JOIN CONSULTAS C ON C.CON_AGENDAMENTO_ID = A.AGD_ID ' +
        'LEFT JOIN PARCERIA_CONFIG PC ON PC.PCO_PARCERIA_ID = A.AGD_PARCERIA_ID ' +
        'WHERE A.AGD_PARCERIA_ID = :PARCERIA_ID ';

      if APacienteId > 0 then
        LSql := LSql + 'AND A.AGD_PACIENTE_ID = :PACIENTE_ID ';

      if Trim(AInicio) <> '' then
      begin
        LDataIni := DateOf(ParseDataISO(AInicio));
        LSql := LSql + 'AND A.AGD_INICIO >= :DATA_INI ';
      end;

      if Trim(AFim) <> '' then
      begin
        LDataFim := DateOf(ParseDataISO(AFim)) + EncodeTime(23, 59, 59, 999);
        LSql := LSql + 'AND A.AGD_INICIO <= :DATA_FIM ';
      end;

      LStatusFiltro := LowerCase(Trim(AStatus));
      if (LStatusFiltro <> '') and (LStatusFiltro <> 'todos') then
      begin
        if MatchText(LStatusFiltro, ['realizada', 'atendida']) then
          LSql := LSql + 'AND LOWER(TRIM(A.AGD_STATUS)) IN (''realizada'', ''atendida'') '
        else
          LSql := LSql + 'AND LOWER(TRIM(A.AGD_STATUS)) = :STATUS ';
      end;

      LBuscaTrim := Trim(ABusca);
      LBuscaNum := SomenteNumeros(LBuscaTrim);
      if LBuscaTrim <> '' then
      begin
        if LBuscaNum <> '' then
          LSql := LSql +
            'AND (UPPER(P.PAC_NOME) LIKE :BUSCA OR UPPER(A.AGD_PROFISSIONAL) LIKE :BUSCA ' +
            'OR UPPER(A.AGD_PROCEDIMENTO) LIKE :BUSCA ' +
            'OR REPLACE(REPLACE(REPLACE(TRIM(COALESCE(P.PAC_CPF, '''')), ''.'', ''''), ''-'', ''''), '' '', '''') LIKE :BUSCA_NUM) '
        else
          LSql := LSql +
            'AND (UPPER(P.PAC_NOME) LIKE :BUSCA OR UPPER(A.AGD_PROFISSIONAL) LIKE :BUSCA ' +
            'OR UPPER(A.AGD_PROCEDIMENTO) LIKE :BUSCA) ';
      end;

      LSql := LSql + 'ORDER BY A.AGD_INICIO DESC, A.AGD_ID DESC';
      LQuery.SQL.Text := LSql;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;

      if APacienteId > 0 then
        LQuery.ParamByName('PACIENTE_ID').AsInteger := APacienteId;
      if Trim(AInicio) <> '' then
        LQuery.ParamByName('DATA_INI').AsDateTime := LDataIni;
      if Trim(AFim) <> '' then
        LQuery.ParamByName('DATA_FIM').AsDateTime := LDataFim;
      if (LStatusFiltro <> '') and (LStatusFiltro <> 'todos') and
         (not MatchText(LStatusFiltro, ['realizada', 'atendida'])) then
        LQuery.ParamByName('STATUS').AsString := LStatusFiltro;
      if LBuscaTrim <> '' then
      begin
        LQuery.ParamByName('BUSCA').AsString := '%' + UpperCase(LBuscaTrim) + '%';
        if LBuscaNum <> '' then
          LQuery.ParamByName('BUSCA_NUM').AsString := '%' + LBuscaNum + '%';
      end;

      LQuery.Open;
      while not LQuery.Eof do
      begin
        Result.AddElement(AgendamentoListRowToJson(LQuery));
        LQuery.Next;
      end;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

class function TPortalParceiroService.AtualizarAgendamento(AParceriaId,
  AAgendamentoId: Integer; const ADados: TJSONObject): TJSONObject;
var
  LProfissionalId, LProcedimentoId, LDuracaoMinutos, LBlocoId: Integer;
  LMinIni, LMinFim: Integer;
  LStatusAtual, LProfNome, LProcNome, LCidadeNorm, LUf, LHoraIni, LHoraFim, LObservacao: string;
  LDataStr, LHoraStr: string;
  LData: TDate;
  LInicioAtual, LInicio, LFim: TDateTime;
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
begin
  if AAgendamentoId <= 0 then
    raise EPortalParceiroValidacao.Create('Agendamento invalido');
  if not Assigned(ADados) then
    raise EPortalParceiroValidacao.Create('Payload invalido');

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LQuery.SQL.Text :=
        'SELECT FIRST 1 AGD_ID, AGD_PROFISSIONAL_ID, AGD_PROCEDIMENTO_ID, AGD_INICIO, AGD_STATUS, ' +
        'AGD_OBSERVACAO ' +
        'FROM AGENDAMENTOS WHERE AGD_ID = :ID AND AGD_PARCERIA_ID = :PARCERIA_ID';
      LQuery.ParamByName('ID').AsInteger := AAgendamentoId;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;
      LQuery.Open;

      if LQuery.IsEmpty then
        raise EPortalParceiroNaoEncontrado.Create('Agendamento nao encontrado');

      LStatusAtual := LowerCase(Trim(LQuery.FieldByName('AGD_STATUS').AsString));
      if not MatchText(LStatusAtual, ['agendada', 'confirmada']) then
        raise EPortalParceiroValidacao.Create(
          'Este agendamento nao pode mais ser alterado pois ja esta em atendimento ou finalizado.');

      LProfissionalId := InteiroJSON(ADados, 'profissional_id', LQuery.FieldByName('AGD_PROFISSIONAL_ID').AsInteger);
      LProcedimentoId := InteiroJSON(ADados, 'procedimento_id', LQuery.FieldByName('AGD_PROCEDIMENTO_ID').AsInteger);
      LInicioAtual := LQuery.FieldByName('AGD_INICIO').AsDateTime;

      LDataStr := TextoJSON(ADados, 'data');
      if LDataStr <> '' then
        LData := ParseDataISO(LDataStr)
      else
        LData := DateOf(LInicioAtual);

      LHoraStr := TextoJSON(ADados, 'hora_inicio');
      if LHoraStr <> '' then
        LHoraIni := LHoraStr
      else
        LHoraIni := FormatDateTime('hh:nn', LInicioAtual);

      LMinIni := HoraParaMinutos(LHoraIni);

      if Assigned(ADados.GetValue('observacao')) then
        LObservacao := Copy(TextoJSON(ADados, 'observacao'), 1, 500)
      else
        LObservacao := Trim(LQuery.FieldByName('AGD_OBSERVACAO').AsString);

      ValidarProfissionalEProcedimentoPermitidos(
        AParceriaId, LProfissionalId, LProcedimentoId, LProfNome, LProcNome, LDuracaoMinutos);
      ObterLocalizacaoParceria(AParceriaId, LCidadeNorm, LUf);

      LMinFim := LMinIni + LDuracaoMinutos;
      if LMinFim > (23 * 60 + 59) then
        raise EPortalParceiroValidacao.Create('Horario de termino ultrapassa o limite do dia');

      LHoraIni := MinutosParaHHMM(LMinIni);
      LHoraFim := MinutosParaHHMM(LMinFim);
      LInicio := DateOf(LData) + EncodeTime(LMinIni div 60, LMinIni mod 60, 0, 0);
      LFim := DateOf(LData) + EncodeTime(LMinFim div 60, LMinFim mod 60, 0, 0);

      // 1. Validar bloco aberto compativel
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT FIRST 1 ADI_ID FROM AGENDA_DISPONIBILIDADE ' +
        'WHERE ADI_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND ADI_DATA = :DATA ' +
        '  AND LOWER(TRIM(ADI_STATUS)) = ''aberta'' ' +
        '  AND ADI_HORA_INICIO <= :INICIO AND ADI_HORA_FIM >= :FIM ' +
        '  AND (ADI_PARCERIA_ID = :PARCERIA_ID OR ' +
        '       (COALESCE(ADI_PARCERIA_ID, 0) = 0 AND UPPER(TRIM(ADI_CIDADE_NORM)) = UPPER(TRIM(:CIDADE_NORM)) ' +
        '        AND UPPER(TRIM(ADI_UF)) = UPPER(TRIM(:UF))))';
      LQuery.ParamByName('PROF_ID').AsInteger := LProfissionalId;
      LQuery.ParamByName('DATA').AsDate := LData;
      LQuery.ParamByName('INICIO').AsString := LHoraIni;
      LQuery.ParamByName('FIM').AsString := LHoraFim;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;
      LQuery.ParamByName('CIDADE_NORM').AsString := LCidadeNorm;
      LQuery.ParamByName('UF').AsString := LUf;
      LQuery.Open;
      if LQuery.IsEmpty then
        raise EPortalParceiroValidacao.Create(
          'Este horario nao pertence a um periodo aberto disponivel para sua otica.');
      LBlocoId := LQuery.FieldByName('ADI_ID').AsInteger;

      // 2. Validar ausencia de pausa
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT COUNT(*) AS TOTAL FROM AGENDA_DISPONIBILIDADE_PAUSAS ' +
        'WHERE ADP_DISPONIBILIDADE_ID = :ADI_ID AND ADP_ATIVO = 1 ' +
        '  AND (:INICIO < ADP_HORA_FIM AND :FIM > ADP_HORA_INICIO)';
      LQuery.ParamByName('ADI_ID').AsInteger := LBlocoId;
      LQuery.ParamByName('INICIO').AsString := LHoraIni;
      LQuery.ParamByName('FIM').AsString := LHoraFim;
      LQuery.Open;
      if LQuery.FieldByName('TOTAL').AsInteger > 0 then
        raise EPortalParceiroValidacao.Create('Este horario coincide com uma pausa da profissional.');

      // 3. Validar ausencia de conflito (excluindo o proprio agendamento)
      LQuery.Close;
      LQuery.SQL.Text :=
        'SELECT COUNT(*) AS TOTAL FROM AGENDAMENTOS ' +
        'WHERE AGD_PROFISSIONAL_ID = :PROF_ID AND AGD_ID <> :ID ' +
        '  AND LOWER(TRIM(AGD_STATUS)) NOT IN (''cancelada'', ''faltou'', ''fila_espera'') ' +
        '  AND (:INICIO < AGD_FIM AND :FIM > AGD_INICIO)';
      LQuery.ParamByName('PROF_ID').AsInteger := LProfissionalId;
      LQuery.ParamByName('ID').AsInteger := AAgendamentoId;
      LQuery.ParamByName('INICIO').AsDateTime := LInicio;
      LQuery.ParamByName('FIM').AsDateTime := LFim;
      LQuery.Open;
      if LQuery.FieldByName('TOTAL').AsInteger > 0 then
        raise EPortalParceiroConflito.Create(
          'Este horario ja esta ocupado. Atualize a grade e escolha outro horario.');

      LQuery.Close;
      LQuery.SQL.Text :=
        'UPDATE AGENDAMENTOS ' +
        'SET AGD_PROFISSIONAL_ID = :PROF_ID, ' +
        '    AGD_PROFISSIONAL = :PROF_NOME, ' +
        '    AGD_PROCEDIMENTO_ID = :PROC_ID, ' +
        '    AGD_PROCEDIMENTO = :PROC_NOME, ' +
        '    AGD_INICIO = :INICIO, ' +
        '    AGD_FIM = :FIM, ' +
        '    AGD_DISPONIBILIDADE_ID = :ADI_ID, ' +
        '    AGD_OBSERVACAO = :OBS ' +
        'WHERE AGD_ID = :ID AND AGD_PARCERIA_ID = :PARCERIA_ID';
      LQuery.ParamByName('PROF_ID').AsInteger := LProfissionalId;
      LQuery.ParamByName('PROF_NOME').AsString := LProfNome;
      LQuery.ParamByName('PROC_ID').AsInteger := LProcedimentoId;
      LQuery.ParamByName('PROC_NOME').AsString := LProcNome;
      LQuery.ParamByName('INICIO').AsDateTime := LInicio;
      LQuery.ParamByName('FIM').AsDateTime := LFim;
      LQuery.ParamByName('ADI_ID').AsInteger := LBlocoId;
      LQuery.ParamByName('OBS').AsString := LObservacao;
      LQuery.ParamByName('ID').AsInteger := AAgendamentoId;
      LQuery.ParamByName('PARCERIA_ID').AsInteger := AParceriaId;
      LQuery.ExecSQL;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;

  Result := ObterAgendamento(AParceriaId, AAgendamentoId);
end;

class function TPortalParceiroService.CancelarAgendamento(AParceriaId,
  AAgendamentoId: Integer; const ADados: TJSONObject): TJSONObject;
var
  LQuery: iQuery;
  LStatusAtual, LMotivoInformado, LMotivoFinal: string;
begin
  if AAgendamentoId <= 0 then
    raise EPortalParceiroValidacao.Create('Agendamento invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 AGD_STATUS FROM AGENDAMENTOS WHERE AGD_ID = :ID AND AGD_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('ID', AAgendamentoId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoEncontrado.Create('Agendamento nao encontrado');

  LStatusAtual := LowerCase(Trim(LQuery.DataSet.FieldByName('AGD_STATUS').AsString));
  if not MatchText(LStatusAtual, ['agendada', 'confirmada']) then
    raise EPortalParceiroValidacao.Create(
      'Este agendamento nao pode mais ser cancelado pois ja esta em atendimento ou finalizado.');

  LMotivoInformado := TextoJSON(ADados, 'motivo');
  if LMotivoInformado <> '' then
    LMotivoFinal := Copy('Cancelado pela otica parceira: ' + LMotivoInformado, 1, 500)
  else
    LMotivoFinal := 'Cancelado pela otica parceira';

  LQuery.Clear;
  LQuery.Add('UPDATE AGENDAMENTOS SET AGD_STATUS = ''cancelada'', AGD_MOTIVO_CANCELAMENTO = :MOTIVO ');
  LQuery.Add('WHERE AGD_ID = :ID AND AGD_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('MOTIVO', LMotivoFinal);
  LQuery.AddParam('ID', AAgendamentoId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.ExecSQL;

  Result := ObterAgendamento(AParceriaId, AAgendamentoId);
end;

class function TPortalParceiroService.ObterReceitaOculos(AParceriaId,
  AAgendamentoId: Integer): TJSONObject;
var
  LQuery: iQuery;
  LConsultaId, LConParceriaId: Integer;
  LStatusCon: string;
  LPacienteObj, LConsultaObj, LClinicaObj, LRecObj, LOdObj, LOeObj, LPertoObj, LPertoOdObj, LPertoOeObj: TJSONObject;
  LReceitasArr: TJSONArray;
  LDtNasc, LConData: TDateTime;
begin
  if AAgendamentoId <= 0 then
    raise EPortalParceiroValidacao.Create('Agendamento invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 A.AGD_ID, A.AGD_INICIO, A.AGD_PROFISSIONAL, A.AGD_PROCEDIMENTO, A.AGD_PARCERIA_ID, ');
  LQuery.Add('P.PAC_ID, P.PAC_NOME, P.PAC_CPF, P.PAC_DATA_NASCIMENTO, ');
  LQuery.Add('COALESCE(C.CON_ID, 0) AS CON_ID, COALESCE(C.CON_STATUS, '''') AS CON_STATUS, ');
  LQuery.Add('C.CON_DATA, COALESCE(C.CON_PARCERIA_ID, 0) AS CON_PARCERIA_ID ');
  LQuery.Add('FROM AGENDAMENTOS A ');
  LQuery.Add('JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ');
  LQuery.Add('LEFT JOIN CONSULTAS C ON C.CON_AGENDAMENTO_ID = A.AGD_ID ');
  LQuery.Add('WHERE A.AGD_ID = :ID AND A.AGD_PARCERIA_ID = :PARCERIA_ID');
  LQuery.AddParam('ID', AAgendamentoId);
  LQuery.AddParam('PARCERIA_ID', AParceriaId);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
    raise EPortalParceiroNaoEncontrado.Create('Agendamento nao encontrado');

  LConsultaId := LQuery.DataSet.FieldByName('CON_ID').AsInteger;
  LConParceriaId := LQuery.DataSet.FieldByName('CON_PARCERIA_ID').AsInteger;
  LStatusCon := LowerCase(Trim(LQuery.DataSet.FieldByName('CON_STATUS').AsString));

  if (LConParceriaId > 0) and (LConParceriaId <> AParceriaId) then
    raise EPortalParceiroNaoEncontrado.Create('Consulta nao vinculada a esta parceria');

  if (LConsultaId <= 0) or (not MatchText(LStatusCon, ['realizada', 'atendida'])) then
    raise EPortalParceiroValidacao.Create(
      'A receita de oculos fica disponivel somente apos a finalizacao da consulta.');

  LPacienteObj := TJSONObject.Create;
  LPacienteObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('PAC_ID').AsInteger));
  LPacienteObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('PAC_NOME').AsString));
  LPacienteObj.AddPair('cpf', FormatarCPF(SomenteNumeros(LQuery.DataSet.FieldByName('PAC_CPF').AsString)));
  if not LQuery.DataSet.FieldByName('PAC_DATA_NASCIMENTO').IsNull then
  begin
    LDtNasc := LQuery.DataSet.FieldByName('PAC_DATA_NASCIMENTO').AsDateTime;
    if LDtNasc > 0 then
      LPacienteObj.AddPair('data_nascimento', FormatDateTime('yyyy-mm-dd', LDtNasc))
    else
      LPacienteObj.AddPair('data_nascimento', '');
  end
  else
    LPacienteObj.AddPair('data_nascimento', '');

  LConData := LQuery.DataSet.FieldByName('CON_DATA').AsDateTime;
  if LConData <= 0 then
    LConData := LQuery.DataSet.FieldByName('AGD_INICIO').AsDateTime;

  LConsultaObj := TJSONObject.Create;
  LConsultaObj.AddPair('id', TJSONNumber.Create(LConsultaId));
  LConsultaObj.AddPair('data', FormatClinicDateISO(LConData));
  LConsultaObj.AddPair('profissional', Trim(LQuery.DataSet.FieldByName('AGD_PROFISSIONAL').AsString));
  LConsultaObj.AddPair('procedimento', Trim(LQuery.DataSet.FieldByName('AGD_PROCEDIMENTO').AsString));

  // Carregar prescricoes de oculos (apenas tabela PRESCRICOES)
  LQuery.Clear;
  LQuery.Add('SELECT REC_ID, REC_TITULO, REC_MODO, ');
  LQuery.Add('REC_OD_ESFERICO, REC_OD_CILINDRICO, REC_OD_EIXO, REC_OD_AV, REC_OD_PRISMA, REC_OD_DNP, ');
  LQuery.Add('REC_OE_ESFERICO, REC_OE_CILINDRICO, REC_OE_EIXO, REC_OE_AV, REC_OE_PRISMA, REC_OE_DNP, ');
  LQuery.Add('REC_OD_PERTO_ESFERICO, REC_OD_PERTO_CILINDRICO, REC_OD_PERTO_EIXO, REC_OD_PERTO_AV, REC_OD_PERTO_PRISMA, REC_OD_PERTO_DNP, ');
  LQuery.Add('REC_OE_PERTO_ESFERICO, REC_OE_PERTO_CILINDRICO, REC_OE_PERTO_EIXO, REC_OE_PERTO_AV, REC_OE_PERTO_PRISMA, REC_OE_PERTO_DNP, ');
  LQuery.Add('REC_ADICAO, REC_LENTE, REC_OBSERVACOES, REC_DATA ');
  LQuery.Add('FROM PRESCRICOES ');
  LQuery.Add('WHERE REC_CONSULTA_ID = :CON_ID ');
  LQuery.Add('ORDER BY REC_DATA DESC, REC_ID DESC');
  LQuery.AddParam('CON_ID', LConsultaId);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
  begin
    LPacienteObj.Free;
    LConsultaObj.Free;
    raise EPortalParceiroNaoEncontrado.Create('Nenhuma receita de oculos registrada para esta consulta.');
  end;

  LReceitasArr := TJSONArray.Create;
  while not LQuery.DataSet.Eof do
  begin
    LOdObj := TJSONObject.Create;
    LOdObj.AddPair('esferico', Trim(LQuery.DataSet.FieldByName('REC_OD_ESFERICO').AsString));
    LOdObj.AddPair('cilindrico', Trim(LQuery.DataSet.FieldByName('REC_OD_CILINDRICO').AsString));
    LOdObj.AddPair('eixo', Trim(LQuery.DataSet.FieldByName('REC_OD_EIXO').AsString));
    LOdObj.AddPair('av', Trim(LQuery.DataSet.FieldByName('REC_OD_AV').AsString));
    LOdObj.AddPair('prisma', Trim(LQuery.DataSet.FieldByName('REC_OD_PRISMA').AsString));
    LOdObj.AddPair('dnp', Trim(LQuery.DataSet.FieldByName('REC_OD_DNP').AsString));

    LOeObj := TJSONObject.Create;
    LOeObj.AddPair('esferico', Trim(LQuery.DataSet.FieldByName('REC_OE_ESFERICO').AsString));
    LOeObj.AddPair('cilindrico', Trim(LQuery.DataSet.FieldByName('REC_OE_CILINDRICO').AsString));
    LOeObj.AddPair('eixo', Trim(LQuery.DataSet.FieldByName('REC_OE_EIXO').AsString));
    LOeObj.AddPair('av', Trim(LQuery.DataSet.FieldByName('REC_OE_AV').AsString));
    LOeObj.AddPair('prisma', Trim(LQuery.DataSet.FieldByName('REC_OE_PRISMA').AsString));
    LOeObj.AddPair('dnp', Trim(LQuery.DataSet.FieldByName('REC_OE_DNP').AsString));

    LPertoOdObj := TJSONObject.Create;
    LPertoOdObj.AddPair('esferico', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_ESFERICO').AsString));
    LPertoOdObj.AddPair('cilindrico', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_CILINDRICO').AsString));
    LPertoOdObj.AddPair('eixo', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_EIXO').AsString));
    LPertoOdObj.AddPair('av', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_AV').AsString));
    LPertoOdObj.AddPair('prisma', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_PRISMA').AsString));
    LPertoOdObj.AddPair('dnp', Trim(LQuery.DataSet.FieldByName('REC_OD_PERTO_DNP').AsString));

    LPertoOeObj := TJSONObject.Create;
    LPertoOeObj.AddPair('esferico', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_ESFERICO').AsString));
    LPertoOeObj.AddPair('cilindrico', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_CILINDRICO').AsString));
    LPertoOeObj.AddPair('eixo', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_EIXO').AsString));
    LPertoOeObj.AddPair('av', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_AV').AsString));
    LPertoOeObj.AddPair('prisma', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_PRISMA').AsString));
    LPertoOeObj.AddPair('dnp', Trim(LQuery.DataSet.FieldByName('REC_OE_PERTO_DNP').AsString));

    LPertoObj := TJSONObject.Create;
    LPertoObj.AddPair('od', LPertoOdObj);
    LPertoObj.AddPair('oe', LPertoOeObj);

    LRecObj := TJSONObject.Create;
    LRecObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('REC_ID').AsInteger));
    LRecObj.AddPair('titulo', Trim(LQuery.DataSet.FieldByName('REC_TITULO').AsString));
    LRecObj.AddPair('modo', LowerCase(Trim(LQuery.DataSet.FieldByName('REC_MODO').AsString)));
    LRecObj.AddPair('od', LOdObj);
    LRecObj.AddPair('oe', LOeObj);
    LRecObj.AddPair('perto', LPertoObj);
    LRecObj.AddPair('adicao', Trim(LQuery.DataSet.FieldByName('REC_ADICAO').AsString));
    LRecObj.AddPair('lente', Trim(LQuery.DataSet.FieldByName('REC_LENTE').AsString));
    LRecObj.AddPair('observacoes', Trim(LQuery.DataSet.FieldByName('REC_OBSERVACOES').AsString));
    if not LQuery.DataSet.FieldByName('REC_DATA').IsNull then
      LRecObj.AddPair('data', FormatClinicDateISO(LQuery.DataSet.FieldByName('REC_DATA').AsDateTime))
    else
      LRecObj.AddPair('data', '');

    LReceitasArr.AddElement(LRecObj);
    LQuery.DataSet.Next;
  end;

  LClinicaObj := TJSONObject.Create;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 1 CFG_NOME, CFG_CNPJ, CFG_TELEFONE, CFG_ENDERECO, ');
  LQuery.Add('CFG_CIDADE, CFG_ESTADO, CFG_CEP FROM CONFIGURACAO_CLINICA ORDER BY CFG_ID');
  LQuery.Open;
  if not LQuery.DataSet.IsEmpty then
  begin
    LClinicaObj.AddPair('nome', Trim(LQuery.DataSet.FieldByName('CFG_NOME').AsString));
    LClinicaObj.AddPair('cnpj', Trim(LQuery.DataSet.FieldByName('CFG_CNPJ').AsString));
    LClinicaObj.AddPair('telefone', Trim(LQuery.DataSet.FieldByName('CFG_TELEFONE').AsString));
    LClinicaObj.AddPair('endereco', Trim(LQuery.DataSet.FieldByName('CFG_ENDERECO').AsString));
    LClinicaObj.AddPair('cidade', Trim(LQuery.DataSet.FieldByName('CFG_CIDADE').AsString));
    LClinicaObj.AddPair('estado', Trim(LQuery.DataSet.FieldByName('CFG_ESTADO').AsString));
    LClinicaObj.AddPair('cep', Trim(LQuery.DataSet.FieldByName('CFG_CEP').AsString));
  end
  else
  begin
    LClinicaObj.AddPair('nome', 'CENTRO VISAO');
    LClinicaObj.AddPair('cnpj', '');
    LClinicaObj.AddPair('telefone', '');
    LClinicaObj.AddPair('endereco', '');
    LClinicaObj.AddPair('cidade', '');
    LClinicaObj.AddPair('estado', '');
    LClinicaObj.AddPair('cep', '');
  end;

  Result := TJSONObject.Create;
  Result.AddPair('agendamento_id', TJSONNumber.Create(AAgendamentoId));
  Result.AddPair('consulta', LConsultaObj);
  Result.AddPair('paciente', LPacienteObj);
  Result.AddPair('clinica', LClinicaObj);
  Result.AddPair('receitas', LReceitasArr);
end;

class function TPortalParceiroService.ListarClientes(AParceriaId: Integer;
  const ABusca: string): TJSONArray;
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LSql, LBuscaTrim, LBuscaNum: string;
  LItem: TJSONObject;
  LTotalRec: Integer;
begin
  Result := TJSONArray.Create;
  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LSql :=
        'SELECT FIRST 300 P.PAC_ID, P.PAC_NOME, P.PAC_CPF, P.PAC_DATA_NASCIMENTO, ' +
        'P.PAC_CELULAR, P.PAC_EMAIL, P.PAC_FOTO, ' +
        '(SELECT COUNT(*) FROM AGENDAMENTOS A1 WHERE A1.AGD_PACIENTE_ID = P.PAC_ID AND A1.AGD_PARCERIA_ID = :P1) AS TOTAL_AGD, ' +
        '(SELECT MAX(A2.AGD_INICIO) FROM AGENDAMENTOS A2 WHERE A2.AGD_PACIENTE_ID = P.PAC_ID AND A2.AGD_PARCERIA_ID = :P2) AS ULTIMO_AGD, ' +
        '(SELECT COUNT(*) FROM CONSULTAS C1 ' +
        '   JOIN PRESCRICOES R1 ON R1.REC_CONSULTA_ID = C1.CON_ID ' +
        '   LEFT JOIN AGENDAMENTOS A3 ON A3.AGD_ID = C1.CON_AGENDAMENTO_ID ' +
        ' WHERE C1.CON_PACIENTE_ID = P.PAC_ID ' +
        '   AND LOWER(TRIM(COALESCE(C1.CON_STATUS, ''''))) IN (''realizada'', ''atendida'') ' +
        '   AND (C1.CON_PARCERIA_ID = :P3 OR (COALESCE(C1.CON_PARCERIA_ID, 0) = 0 AND A3.AGD_PARCERIA_ID = :P4))) AS TOTAL_RECEITAS ' +
        'FROM PACIENTES P ' +
        'WHERE COALESCE(P.PAC_ATIVO, 1) = 1 ' +
        '  AND (EXISTS (SELECT 1 FROM AGENDAMENTOS A4 WHERE A4.AGD_PACIENTE_ID = P.PAC_ID AND A4.AGD_PARCERIA_ID = :P5) ' +
        '       OR EXISTS (SELECT 1 FROM CONSULTAS C2 WHERE C2.CON_PACIENTE_ID = P.PAC_ID AND C2.CON_PARCERIA_ID = :P6)) ';

      LBuscaTrim := Trim(ABusca);
      LBuscaNum := SomenteNumeros(LBuscaTrim);
      if LBuscaTrim <> '' then
      begin
        if LBuscaNum <> '' then
          LSql := LSql +
            'AND (UPPER(P.PAC_NOME) LIKE :BUSCA OR UPPER(P.PAC_EMAIL) LIKE :BUSCA ' +
            'OR REPLACE(REPLACE(REPLACE(TRIM(COALESCE(P.PAC_CPF, '''')), ''.'', ''''), ''-'', ''''), '' '', '''') LIKE :BUSCA_NUM ' +
            'OR REPLACE(REPLACE(REPLACE(REPLACE(TRIM(COALESCE(P.PAC_CELULAR, '''')), ''('', ''''), '')'', ''''), ''-'', ''''), '' '', '''') LIKE :BUSCA_NUM) '
        else
          LSql := LSql +
            'AND (UPPER(P.PAC_NOME) LIKE :BUSCA OR UPPER(P.PAC_EMAIL) LIKE :BUSCA) ';
      end;

      LSql := LSql + 'ORDER BY 9 DESC NULLS LAST, P.PAC_NOME ASC';
      LQuery.SQL.Text := LSql;
      LQuery.ParamByName('P1').AsInteger := AParceriaId;
      LQuery.ParamByName('P2').AsInteger := AParceriaId;
      LQuery.ParamByName('P3').AsInteger := AParceriaId;
      LQuery.ParamByName('P4').AsInteger := AParceriaId;
      LQuery.ParamByName('P5').AsInteger := AParceriaId;
      LQuery.ParamByName('P6').AsInteger := AParceriaId;
      if LBuscaTrim <> '' then
      begin
        LQuery.ParamByName('BUSCA').AsString := '%' + UpperCase(LBuscaTrim) + '%';
        if LBuscaNum <> '' then
          LQuery.ParamByName('BUSCA_NUM').AsString := '%' + LBuscaNum + '%';
      end;

      LQuery.Open;
      while not LQuery.Eof do
      begin
        LItem := PacientePortalJson(LQuery);
        LTotalRec := LQuery.FieldByName('TOTAL_RECEITAS').AsInteger;
        LItem.AddPair('total_agendamentos', TJSONNumber.Create(LQuery.FieldByName('TOTAL_AGD').AsInteger));
        if not LQuery.FieldByName('ULTIMO_AGD').IsNull then
          LItem.AddPair('ultimo_agendamento_em', FormatClinicDateISO(LQuery.FieldByName('ULTIMO_AGD').AsDateTime))
        else
          LItem.AddPair('ultimo_agendamento_em', '');
        LItem.AddPair('total_receitas_oculos', TJSONNumber.Create(LTotalRec));
        LItem.AddPair('tem_receita_oculos', TJSONBool.Create(LTotalRec > 0));
        LItem.AddPair('somente_leitura', TJSONBool.Create(True));
        Result.AddElement(LItem);
        LQuery.Next;
      end;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

class function TPortalParceiroService.ObterRelatorios(AParceriaId: Integer;
  const AInicio, AFim, AStatus: string): TJSONObject;
var
  LHoje: TDate;
  LDataIni, LDataFim: TDate;
  LIniISO, LFimISO, LItemStatus: string;
  LItens: TJSONArray;
  I, LTotal, LAgendadas, LConfirmadas, LFilaEspera, LEmAtend, LAtendidas, LFaltou, LCanceladas: Integer;
  LObj, LPeriodoObj, LResumoObj: TJSONObject;
begin
  LHoje := DateOf(TConstants.AgoraClinica);
  if Trim(AInicio) <> '' then
    LDataIni := ParseDataISO(AInicio)
  else
    LDataIni := EncodeDate(YearOf(LHoje), MonthOf(LHoje), 1);

  if Trim(AFim) <> '' then
    LDataFim := ParseDataISO(AFim)
  else
    LDataFim := EndOfAMonth(YearOf(LHoje), MonthOf(LHoje));

  LIniISO := FormatDateTime('yyyy-mm-dd', LDataIni);
  LFimISO := FormatDateTime('yyyy-mm-dd', LDataFim);

  LItens := ListarAgendamentos(AParceriaId, LIniISO, LFimISO, AStatus, '', 0);

  LTotal := LItens.Count;
  LAgendadas := 0;
  LConfirmadas := 0;
  LFilaEspera := 0;
  LEmAtend := 0;
  LAtendidas := 0;
  LFaltou := 0;
  LCanceladas := 0;

  for I := 0 to LItens.Count - 1 do
  begin
    LObj := LItens.Items[I] as TJSONObject;
    LItemStatus := LowerCase(Trim(LObj.GetValue<string>('status', '')));
    if LItemStatus = 'agendada' then
      Inc(LAgendadas)
    else if LItemStatus = 'confirmada' then
      Inc(LConfirmadas)
    else if LItemStatus = 'fila_espera' then
      Inc(LFilaEspera)
    else if LItemStatus = 'em_atendimento' then
      Inc(LEmAtend)
    else if MatchText(LItemStatus, ['realizada', 'atendida']) then
      Inc(LAtendidas)
    else if LItemStatus = 'faltou' then
      Inc(LFaltou)
    else if LItemStatus = 'cancelada' then
      Inc(LCanceladas);
  end;

  LPeriodoObj := TJSONObject.Create;
  LPeriodoObj.AddPair('inicio', LIniISO);
  LPeriodoObj.AddPair('fim', LFimISO);

  LResumoObj := TJSONObject.Create;
  LResumoObj.AddPair('total', TJSONNumber.Create(LTotal));
  LResumoObj.AddPair('agendadas', TJSONNumber.Create(LAgendadas));
  LResumoObj.AddPair('confirmadas', TJSONNumber.Create(LConfirmadas));
  LResumoObj.AddPair('fila_espera', TJSONNumber.Create(LFilaEspera));
  LResumoObj.AddPair('em_atendimento', TJSONNumber.Create(LEmAtend));
  LResumoObj.AddPair('atendidas', TJSONNumber.Create(LAtendidas));
  LResumoObj.AddPair('faltou', TJSONNumber.Create(LFaltou));
  LResumoObj.AddPair('canceladas', TJSONNumber.Create(LCanceladas));

  Result := TJSONObject.Create;
  Result.AddPair('periodo', LPeriodoObj);
  Result.AddPair('resumo', LResumoObj);
  Result.AddPair('itens', LItens);
end;

end.
