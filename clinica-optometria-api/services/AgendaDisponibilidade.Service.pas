unit AgendaDisponibilidade.Service;

interface

uses
  System.JSON,
  System.SysUtils;

type
  EAgendaDisponibilidadeValidacao = class(Exception);
  EAgendaDisponibilidadeNaoEncontrada = class(Exception);

  TAgendaDisponibilidadeService = class
  public
    class function Listar(const AInicio, AFim, AProfissionalId: string;
      AIncluirCanceladas: Boolean = False): TJSONArray;
    class function ObterPorId(AId: Integer): TJSONObject;
    class function Criar(AUsuarioId: Integer; const ADados: TJSONObject): TJSONObject;
    class function ImpactoCancelamento(AId: Integer): TJSONObject;
    class function Cancelar(AId, AUsuarioId: Integer; const AMotivo: string): TJSONObject;
    class function ImpactoPausa(AId: Integer; const ADados: TJSONObject): TJSONObject;
    class function CriarPausa(AId, AUsuarioId: Integer; const ADados: TJSONObject): TJSONObject;
    class function RemoverPausa(AId, APausaId: Integer): TJSONObject;
  end;

implementation

uses
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  System.DateUtils,
  System.Generics.Collections,
  System.StrUtils,
  System.Variants,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  UnitFunctions,
  UnitAgendaDisponibilidade.Model,
  UnitAgendaDisponibilidadePausa.Model;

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

function BoolJSON(const ADados: TJSONObject; const AChave: string;
  APadrao: Boolean = False): Boolean;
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

function ValidarHoraHHMM(const AHora: string): Integer;
var
  LTexto: string;
  LHora, LMinuto: Integer;
begin
  LTexto := Trim(AHora);
  if (Length(LTexto) <> 5) or (LTexto[3] <> ':') then
    raise EAgendaDisponibilidadeValidacao.Create('Horario invalido. Use formato HH:MM');
  if (not CharInSet(LTexto[1], ['0'..'9'])) or
     (not CharInSet(LTexto[2], ['0'..'9'])) or
     (not CharInSet(LTexto[4], ['0'..'9'])) or
     (not CharInSet(LTexto[5], ['0'..'9'])) then
    raise EAgendaDisponibilidadeValidacao.Create('Horario invalido. Use formato HH:MM');

  LHora := StrToIntDef(Copy(LTexto, 1, 2), -1);
  LMinuto := StrToIntDef(Copy(LTexto, 4, 2), -1);
  if (LHora < 0) or (LHora > 23) or (LMinuto < 0) or (LMinuto > 59) then
    raise EAgendaDisponibilidadeValidacao.Create('Horario fora do intervalo valido (00:00 a 23:59)');

  Result := (LHora * 60) + LMinuto;
end;

function ParseDataISO(const AData: string): TDate;
var
  LTexto: string;
  LAno, LMes, LDia: Integer;
  LTemp: TDateTime;
begin
  LTexto := Copy(Trim(AData), 1, 10);
  if (Length(LTexto) <> 10) or (LTexto[5] <> '-') or (LTexto[8] <> '-') then
    raise EAgendaDisponibilidadeValidacao.Create('Data invalida. Use formato YYYY-MM-DD');

  LAno := StrToIntDef(Copy(LTexto, 1, 4), 0);
  LMes := StrToIntDef(Copy(LTexto, 6, 2), 0);
  LDia := StrToIntDef(Copy(LTexto, 9, 2), 0);
  if not TryEncodeDate(LAno, LMes, LDia, LTemp) then
    raise EAgendaDisponibilidadeValidacao.Create('Data invalida');

  Result := DateOf(LTemp);
end;

function MontarTimestamp(AData: TDate; const AHoraHHMM: string): TDateTime;
var
  LMinutos: Integer;
begin
  LMinutos := ValidarHoraHHMM(AHoraHHMM);
  Result := DateOf(AData) + EncodeTime(LMinutos div 60, LMinutos mod 60, 0, 0);
end;

function ListarPausasDoBloco(ADisponibilidadeId: Integer): TJSONArray;
var
  LQuery: iQuery;
  LObj: TJSONObject;
begin
  Result := TJSONArray.Create;
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT ADP_ID, ADP_HORA_INICIO, ADP_HORA_FIM, ADP_MOTIVO ');
  LQuery.Add('FROM AGENDA_DISPONIBILIDADE_PAUSAS ');
  LQuery.Add('WHERE ADP_DISPONIBILIDADE_ID = :ID AND ADP_ATIVO = 1 ');
  LQuery.Add('ORDER BY ADP_HORA_INICIO, ADP_ID');
  LQuery.AddParam('ID', ADisponibilidadeId);
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    LObj := TJSONObject.Create;
    LObj.AddPair('id', TJSONNumber.Create(LQuery.DataSet.FieldByName('ADP_ID').AsInteger));
    LObj.AddPair('hora_inicio', Trim(LQuery.DataSet.FieldByName('ADP_HORA_INICIO').AsString));
    LObj.AddPair('hora_fim', Trim(LQuery.DataSet.FieldByName('ADP_HORA_FIM').AsString));
    LObj.AddPair('motivo', Trim(LQuery.DataSet.FieldByName('ADP_MOTIVO').AsString));
    Result.AddElement(LObj);
    LQuery.DataSet.Next;
  end;
end;

function ListarAgendamentosAfetados(AQuery: TFDQuery; AProfissionalId: Integer;
  const AInicio, AFim: TDateTime): TJSONArray;
var
  LItem: TJSONObject;
  LIniAgd, LFimAgd: TDateTime;
begin
  Result := TJSONArray.Create;
  AQuery.Close;
  AQuery.SQL.Text :=
    'SELECT A.AGD_ID, A.AGD_PACIENTE_ID, P.PAC_NOME, A.AGD_INICIO, A.AGD_FIM, ' +
    'A.AGD_STATUS, COALESCE(A.AGD_PARCERIA_ID, 0) AS AGD_PARCERIA_ID, ' +
    'PA.PAR_NOME, ' +
    'COALESCE(A.AGD_ORIGEM, ''clinica'') AS AGD_ORIGEM ' +
    'FROM AGENDAMENTOS A ' +
    'JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ' +
    'LEFT JOIN PARCERIAS PA ON PA.PAR_ID = A.AGD_PARCERIA_ID ' +
    'WHERE A.AGD_PROFISSIONAL_ID = :PROF_ID ' +
    '  AND LOWER(TRIM(A.AGD_STATUS)) IN (''agendada'', ''confirmada'', ''fila_espera'', ''em_atendimento'') ' +
    '  AND (:INICIO < A.AGD_FIM AND :FIM > A.AGD_INICIO) ' +
    'ORDER BY A.AGD_INICIO';
  AQuery.ParamByName('PROF_ID').AsInteger := AProfissionalId;
  AQuery.ParamByName('INICIO').AsDateTime := AInicio;
  AQuery.ParamByName('FIM').AsDateTime := AFim;
  AQuery.Open;

  while not AQuery.Eof do
  begin
    LIniAgd := AQuery.FieldByName('AGD_INICIO').AsDateTime;
    LFimAgd := AQuery.FieldByName('AGD_FIM').AsDateTime;
    LItem := TJSONObject.Create;
    LItem.AddPair('id', TJSONNumber.Create(AQuery.FieldByName('AGD_ID').AsInteger));
    LItem.AddPair('paciente_id', TJSONNumber.Create(AQuery.FieldByName('AGD_PACIENTE_ID').AsInteger));
    LItem.AddPair('paciente', Trim(AQuery.FieldByName('PAC_NOME').AsString));
    LItem.AddPair('inicio', FormatClinicDateISO(LIniAgd));
    LItem.AddPair('fim', FormatClinicDateISO(LFimAgd));
    LItem.AddPair('hora_inicio', FormatDateTime('hh:nn', LIniAgd));
    LItem.AddPair('hora_fim', FormatDateTime('hh:nn', LFimAgd));
    LItem.AddPair('status', LowerCase(Trim(AQuery.FieldByName('AGD_STATUS').AsString)));
    LItem.AddPair('parceria_id', TJSONNumber.Create(AQuery.FieldByName('AGD_PARCERIA_ID').AsInteger));
    LItem.AddPair('parceria', Trim(AQuery.FieldByName('PAR_NOME').AsString));
    LItem.AddPair('origem', LowerCase(Trim(AQuery.FieldByName('AGD_ORIGEM').AsString)));
    Result.AddElement(LItem);
    AQuery.Next;
  end;
end;

function ContarAgendamentosAtivos(AProfissionalId: Integer; AData: TDate;
  const AHoraInicio, AHoraFim: string): Integer;
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LInicio, LFim: TDateTime;
begin
  LInicio := MontarTimestamp(AData, AHoraInicio);
  LFim := MontarTimestamp(AData, AHoraFim);

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LQuery.SQL.Text :=
        'SELECT COUNT(*) AS TOTAL FROM AGENDAMENTOS ' +
        'WHERE AGD_PROFISSIONAL_ID = :PROF_ID ' +
        '  AND LOWER(TRIM(AGD_STATUS)) IN (''agendada'', ''confirmada'', ''fila_espera'', ''em_atendimento'') ' +
        '  AND (:INICIO < AGD_FIM AND :FIM > AGD_INICIO)';
      LQuery.ParamByName('PROF_ID').AsInteger := AProfissionalId;
      LQuery.ParamByName('INICIO').AsDateTime := LInicio;
      LQuery.ParamByName('FIM').AsDateTime := LFim;
      LQuery.Open;
      Result := LQuery.FieldByName('TOTAL').AsInteger;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

function BlocoParaJson(ADataSet: TDataSet): TJSONObject;
var
  LId, LProfId: Integer;
  LData: TDate;
  LHoraIni, LHoraFim: string;
begin
  LId := ADataSet.FieldByName('ADI_ID').AsInteger;
  LProfId := ADataSet.FieldByName('ADI_PROFISSIONAL_ID').AsInteger;
  LData := DateOf(ADataSet.FieldByName('ADI_DATA').AsDateTime);
  LHoraIni := Trim(ADataSet.FieldByName('ADI_HORA_INICIO').AsString);
  LHoraFim := Trim(ADataSet.FieldByName('ADI_HORA_FIM').AsString);

  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(LId));
  Result.AddPair('profissional_id', TJSONNumber.Create(LProfId));
  Result.AddPair('profissional', Trim(ADataSet.FieldByName('FUN_NOME').AsString));
  Result.AddPair('data', FormatDateTime('yyyy-mm-dd', LData));
  Result.AddPair('hora_inicio', LHoraIni);
  Result.AddPair('hora_fim', LHoraFim);
  Result.AddPair('cidade', Trim(ADataSet.FieldByName('ADI_CIDADE').AsString));
  Result.AddPair('estado', Trim(ADataSet.FieldByName('ADI_UF').AsString));
  Result.AddPair('cidade_norm', Trim(ADataSet.FieldByName('ADI_CIDADE_NORM').AsString));
  Result.AddPair('parceria_id', TJSONNumber.Create(ADataSet.FieldByName('ADI_PARCERIA_ID').AsInteger));
  Result.AddPair('parceria', Trim(ADataSet.FieldByName('PAR_NOME').AsString));
  Result.AddPair('status', LowerCase(Trim(ADataSet.FieldByName('ADI_STATUS').AsString)));
  Result.AddPair('observacao', Trim(ADataSet.FieldByName('ADI_OBSERVACAO').AsString));
  Result.AddPair('pausas', ListarPausasDoBloco(LId));
  Result.AddPair('total_agendamentos_ativos',
    TJSONNumber.Create(ContarAgendamentosAtivos(LProfId, LData, LHoraIni, LHoraFim)));
end;

function TemEmAtendimento(const AAgendamentos: TJSONArray): Boolean;
var
  I: Integer;
  LObj: TJSONObject;
begin
  Result := False;
  for I := 0 to AAgendamentos.Count - 1 do
  begin
    LObj := AAgendamentos.Items[I] as TJSONObject;
    if SameText(LObj.GetValue<string>('status', ''), 'em_atendimento') then
      Exit(True);
  end;
end;

class function TAgendaDisponibilidadeService.Listar(const AInicio, AFim,
  AProfissionalId: string; AIncluirCanceladas: Boolean): TJSONArray;
var
  LQuery: iQuery;
  LProfId: Integer;
  LDataInicio, LDataFim: TDate;
begin
  Result := TJSONArray.Create;
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT D.ADI_ID, D.ADI_PROFISSIONAL_ID, F.FUN_NOME, D.ADI_DATA, ');
  LQuery.Add('D.ADI_HORA_INICIO, D.ADI_HORA_FIM, D.ADI_CIDADE, D.ADI_UF, D.ADI_CIDADE_NORM, ');
  LQuery.Add('COALESCE(D.ADI_PARCERIA_ID, 0) AS ADI_PARCERIA_ID, P.PAR_NOME, ');
  LQuery.Add('D.ADI_STATUS, D.ADI_OBSERVACAO ');
  LQuery.Add('FROM AGENDA_DISPONIBILIDADE D ');
  LQuery.Add('JOIN FUNCIONARIOS F ON F.FUN_CODIGO = D.ADI_PROFISSIONAL_ID ');
  LQuery.Add('LEFT JOIN PARCERIAS P ON P.PAR_ID = D.ADI_PARCERIA_ID ');
  LQuery.Add('WHERE 1 = 1 ');

  if not AIncluirCanceladas then
    LQuery.Add('AND LOWER(TRIM(D.ADI_STATUS)) = ''aberta'' ');

  if Trim(AInicio) <> '' then
  begin
    LDataInicio := ParseDataISO(AInicio);
    LQuery.Add('AND D.ADI_DATA >= :INICIO ');
    LQuery.AddParam('INICIO', VarFromDateTime(LDataInicio));
  end;

  if Trim(AFim) <> '' then
  begin
    LDataFim := ParseDataISO(AFim);
    LQuery.Add('AND D.ADI_DATA <= :FIM ');
    LQuery.AddParam('FIM', VarFromDateTime(LDataFim));
  end;

  LProfId := StrToIntDef(Trim(AProfissionalId), 0);
  if LProfId > 0 then
  begin
    LQuery.Add('AND D.ADI_PROFISSIONAL_ID = :PROF_ID ');
    LQuery.AddParam('PROF_ID', LProfId);
  end;

  LQuery.Add('ORDER BY D.ADI_DATA, D.ADI_HORA_INICIO, D.ADI_ID');
  LQuery.Open;
  while not LQuery.DataSet.Eof do
  begin
    Result.AddElement(BlocoParaJson(LQuery.DataSet));
    LQuery.DataSet.Next;
  end;
end;

class function TAgendaDisponibilidadeService.ObterPorId(AId: Integer): TJSONObject;
var
  LQuery: iQuery;
begin
  if AId <= 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Bloco de agenda invalido');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT D.ADI_ID, D.ADI_PROFISSIONAL_ID, F.FUN_NOME, D.ADI_DATA, ');
  LQuery.Add('D.ADI_HORA_INICIO, D.ADI_HORA_FIM, D.ADI_CIDADE, D.ADI_UF, D.ADI_CIDADE_NORM, ');
  LQuery.Add('COALESCE(D.ADI_PARCERIA_ID, 0) AS ADI_PARCERIA_ID, P.PAR_NOME, ');
  LQuery.Add('D.ADI_STATUS, D.ADI_OBSERVACAO ');
  LQuery.Add('FROM AGENDA_DISPONIBILIDADE D ');
  LQuery.Add('JOIN FUNCIONARIOS F ON F.FUN_CODIGO = D.ADI_PROFISSIONAL_ID ');
  LQuery.Add('LEFT JOIN PARCERIAS P ON P.PAR_ID = D.ADI_PARCERIA_ID ');
  LQuery.Add('WHERE D.ADI_ID = :ID');
  LQuery.AddParam('ID', AId);
  LQuery.Open;

  if LQuery.DataSet.IsEmpty then
    raise EAgendaDisponibilidadeNaoEncontrada.Create('Bloco de disponibilidade nao encontrado');

  Result := BlocoParaJson(LQuery.DataSet);
end;

class function TAgendaDisponibilidadeService.Criar(AUsuarioId: Integer;
  const ADados: TJSONObject): TJSONObject;
type
  TPausaItem = record
    HoraInicio: string;
    HoraFim: string;
    MinInicio: Integer;
    MinFim: Integer;
    Motivo: string;
  end;
var
  LProfissionalId, LParceriaId: Integer;
  LData: TDate;
  LHoraIni, LHoraFim, LCidade, LUf, LCidadeNorm, LObservacao: string;
  LMinIni, LMinFim: Integer;
  LQuery: iQuery;
  LPausasArr: TJSONArray;
  LPausas: TList<TPausaItem>;
  LPausaObj: TJSONObject;
  LPausaRec, LOutra: TPausaItem;
  I, J: Integer;
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LFdQuery: TFDQuery;
  LAfetados: TJSONArray;
  LBloco: TModelAgendaDisponibilidade;
  LPausaModel: TModelAgendaDisponibilidadePausa;
begin
  if not Assigned(ADados) then
    raise EAgendaDisponibilidadeValidacao.Create('Payload invalido');

  LProfissionalId := InteiroJSON(ADados, 'profissional_id', 0);
  if LProfissionalId <= 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Profissional e obrigatorio');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FUN_CODIGO FROM FUNCIONARIOS WHERE FUN_CODIGO = :ID ');
  LQuery.Add('AND UPPER(TRIM(COALESCE(FUN_ESTADO, ''''))) = ''ATIVO'' AND COALESCE(FUN_ATENDE, 0) = 1');
  LQuery.AddParam('ID', LProfissionalId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EAgendaDisponibilidadeValidacao.Create('Profissional ativo e habilitado para atendimento nao encontrado');

  LData := ParseDataISO(TextoJSON(ADados, 'data'));
  LHoraIni := TextoJSON(ADados, 'hora_inicio');
  LHoraFim := TextoJSON(ADados, 'hora_fim');
  LMinIni := ValidarHoraHHMM(LHoraIni);
  LMinFim := ValidarHoraHHMM(LHoraFim);
  if LMinFim <= LMinIni then
    raise EAgendaDisponibilidadeValidacao.Create('Horario fim deve ser maior que horario inicio');

  LCidade := TextoJSON(ADados, 'cidade');
  LUf := UpperCase(TextoJSON(ADados, 'estado'));
  if LCidade = '' then
    raise EAgendaDisponibilidadeValidacao.Create('Cidade e obrigatoria');
  if Length(LCidade) > 100 then
    raise EAgendaDisponibilidadeValidacao.Create('Cidade deve possuir no maximo 100 caracteres');
  if Length(LUf) <> 2 then
    raise EAgendaDisponibilidadeValidacao.Create('UF deve possuir 2 letras');

  LCidadeNorm := NormalizarTextoBusca(LCidade);
  LObservacao := TextoJSON(ADados, 'observacao');
  if Length(LObservacao) > 500 then
    raise EAgendaDisponibilidadeValidacao.Create('Observacao deve possuir no maximo 500 caracteres');

  LParceriaId := InteiroJSON(ADados, 'parceria_id', 0);
  if LParceriaId > 0 then
  begin
    LQuery.Clear;
    LQuery.Add('SELECT PAR_NOME, PAR_CIDADE, PAR_UF, PAR_CIDADE_NORM, PAR_ATIVO ');
    LQuery.Add('FROM PARCERIAS WHERE PAR_ID = :ID');
    LQuery.AddParam('ID', LParceriaId);
    LQuery.Open;
    if LQuery.DataSet.IsEmpty or (LQuery.DataSet.FieldByName('PAR_ATIVO').AsInteger <> 1) then
      raise EAgendaDisponibilidadeValidacao.Create('Otica parceira ativa nao encontrada');

    if (not SameText(Trim(LQuery.DataSet.FieldByName('PAR_CIDADE_NORM').AsString), LCidadeNorm)) or
       (not SameText(Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString), LUf)) then
      raise EAgendaDisponibilidadeValidacao.Create(Format(
        'A otica selecionada pertence a %s/%s e nao corresponde a %s/%s',
        [Trim(LQuery.DataSet.FieldByName('PAR_CIDADE').AsString),
         Trim(LQuery.DataSet.FieldByName('PAR_UF').AsString),
         LCidade, LUf]));
  end;

  LQuery.Clear;
  LQuery.Add('SELECT COUNT(*) FROM AGENDA_DISPONIBILIDADE ');
  LQuery.Add('WHERE ADI_PROFISSIONAL_ID = :PROF_ID AND ADI_DATA = :DATA ');
  LQuery.Add('  AND LOWER(TRIM(ADI_STATUS)) = ''aberta'' ');
  LQuery.Add('  AND (:INICIO < ADI_HORA_FIM AND :FIM > ADI_HORA_INICIO)');
  LQuery.AddParam('PROF_ID', LProfissionalId);
  LQuery.AddParam('DATA', VarFromDateTime(LData));
  LQuery.AddParam('INICIO', LHoraIni);
  LQuery.AddParam('FIM', LHoraFim);
  LQuery.Open;
  if LQuery.DataSet.Fields[0].AsInteger > 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Ja existe um periodo aberto sobreposto para este profissional nesta data');

  LPausas := TList<TPausaItem>.Create;
  try
    if ADados.TryGetValue<TJSONArray>('pausas', LPausasArr) then
    begin
      for I := 0 to LPausasArr.Count - 1 do
      begin
        if not (LPausasArr.Items[I] is TJSONObject) then
          raise EAgendaDisponibilidadeValidacao.Create('Formato de pausa invalido');
        LPausaObj := LPausasArr.Items[I] as TJSONObject;
        LPausaRec.HoraInicio := TextoJSON(LPausaObj, 'hora_inicio');
        LPausaRec.HoraFim := TextoJSON(LPausaObj, 'hora_fim');
        LPausaRec.Motivo := TextoJSON(LPausaObj, 'motivo');
        LPausaRec.MinInicio := ValidarHoraHHMM(LPausaRec.HoraInicio);
        LPausaRec.MinFim := ValidarHoraHHMM(LPausaRec.HoraFim);

        if LPausaRec.MinFim <= LPausaRec.MinInicio then
          raise EAgendaDisponibilidadeValidacao.Create('Horario fim da pausa deve ser maior que o inicio');
        if (LPausaRec.MinInicio < LMinIni) or (LPausaRec.MinFim > LMinFim) then
          raise EAgendaDisponibilidadeValidacao.Create('Todas as pausas devem estar dentro do horario do periodo aberto');
        if Length(LPausaRec.Motivo) > 200 then
          raise EAgendaDisponibilidadeValidacao.Create('Motivo da pausa deve possuir no maximo 200 caracteres');

        for J := 0 to LPausas.Count - 1 do
        begin
          LOutra := LPausas[J];
          if (LPausaRec.MinInicio < LOutra.MinFim) and (LPausaRec.MinFim > LOutra.MinInicio) then
            raise EAgendaDisponibilidadeValidacao.Create('Existem pausas com horarios sobrepostos');
        end;
        LPausas.Add(LPausaRec);
      end;
    end;

    // Verifica se ja existem agendamentos ativos colidindo com pausas iniciais
    if LPausas.Count > 0 then
    begin
      LIndiceConexao := TDatabase.Connection.Connected;
      try
        LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
        LFdQuery := TFDQuery.Create(nil);
        try
          LFdQuery.Connection := LConn;
          for I := 0 to LPausas.Count - 1 do
          begin
            LAfetados := ListarAgendamentosAfetados(
              LFdQuery,
              LProfissionalId,
              MontarTimestamp(LData, LPausas[I].HoraInicio),
              MontarTimestamp(LData, LPausas[I].HoraFim)
            );
            try
              if LAfetados.Count > 0 then
                raise EAgendaDisponibilidadeValidacao.Create(Format(
                  'Ja existe agendamento ativo no intervalo da pausa (%s as %s)',
                  [LPausas[I].HoraInicio, LPausas[I].HoraFim]));
            finally
              LAfetados.Free;
            end;
          end;
        finally
          LFdQuery.Free;
        end;
      finally
        TDatabase.Connection.Disconnected(LIndiceConexao);
      end;
    end;

    LBloco := TModelAgendaDisponibilidade.Create(TDatabase.Connection);
    try
      LBloco.Id := LBloco.GeraCodigo('ADI_ID');
      LBloco.ProfissionalId := LProfissionalId;
      LBloco.Data := LData;
      LBloco.HoraInicio := LHoraIni;
      LBloco.HoraFim := LHoraFim;
      LBloco.Cidade := LCidade;
      LBloco.Uf := LUf;
      LBloco.CidadeNorm := LCidadeNorm;
      LBloco.ParceriaId := LParceriaId;
      LBloco.Status := 'aberta';
      LBloco.Observacao := LObservacao;
      LBloco.CriadoPor := AUsuarioId;
      LBloco.CriadoEm := TConstants.AgoraClinica;
      LBloco.SalvaNoBanco(1);

      for I := 0 to LPausas.Count - 1 do
      begin
        LPausaModel := TModelAgendaDisponibilidadePausa.Create(TDatabase.Connection);
        try
          LPausaModel.Id := LPausaModel.GeraCodigo('ADP_ID');
          LPausaModel.DisponibilidadeId := LBloco.Id;
          LPausaModel.HoraInicio := LPausas[I].HoraInicio;
          LPausaModel.HoraFim := LPausas[I].HoraFim;
          LPausaModel.Motivo := LPausas[I].Motivo;
          LPausaModel.Ativo := 1;
          LPausaModel.CriadoPor := AUsuarioId;
          LPausaModel.CriadoEm := TConstants.AgoraClinica;
          LPausaModel.SalvaNoBanco(1);
        finally
          LPausaModel.Free;
        end;
      end;

      Result := ObterPorId(LBloco.Id);
    finally
      LBloco.Free;
    end;
  finally
    LPausas.Free;
  end;
end;

class function TAgendaDisponibilidadeService.ImpactoCancelamento(AId: Integer): TJSONObject;
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LProfId: Integer;
  LData: TDate;
  LHoraIni, LHoraFim, LStatus: string;
  LAfetados: TJSONArray;
begin
  if AId <= 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Bloco de agenda invalido');

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LQuery.SQL.Text :=
        'SELECT ADI_PROFISSIONAL_ID, ADI_DATA, ADI_HORA_INICIO, ADI_HORA_FIM, ADI_STATUS ' +
        'FROM AGENDA_DISPONIBILIDADE WHERE ADI_ID = :ID';
      LQuery.ParamByName('ID').AsInteger := AId;
      LQuery.Open;

      if LQuery.IsEmpty then
        raise EAgendaDisponibilidadeNaoEncontrada.Create('Bloco de disponibilidade nao encontrado');

      LStatus := LowerCase(Trim(LQuery.FieldByName('ADI_STATUS').AsString));
      if LStatus <> 'aberta' then
        raise EAgendaDisponibilidadeValidacao.Create('Este periodo ja foi cancelado');

      LProfId := LQuery.FieldByName('ADI_PROFISSIONAL_ID').AsInteger;
      LData := DateOf(LQuery.FieldByName('ADI_DATA').AsDateTime);
      LHoraIni := Trim(LQuery.FieldByName('ADI_HORA_INICIO').AsString);
      LHoraFim := Trim(LQuery.FieldByName('ADI_HORA_FIM').AsString);

      LAfetados := ListarAgendamentosAfetados(
        LQuery, LProfId, MontarTimestamp(LData, LHoraIni), MontarTimestamp(LData, LHoraFim));

      Result := TJSONObject.Create;
      Result.AddPair('disponibilidade_id', TJSONNumber.Create(AId));
      Result.AddPair('total_afetados', TJSONNumber.Create(LAfetados.Count));
      Result.AddPair('tem_em_atendimento', TJSONBool.Create(TemEmAtendimento(LAfetados)));
      Result.AddPair('agendamentos', LAfetados);
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

class function TAgendaDisponibilidadeService.Cancelar(AId, AUsuarioId: Integer;
  const AMotivo: string): TJSONObject;
var
  LIndiceConexao: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LProfId, I, LAgdId, LParceriaId, LProxNotifId, LCancelados, LNotifs: Integer;
  LData: TDate;
  LHoraIni, LHoraFim, LCidade, LUf, LStatus, LMotivoLimpo, LMotivoAgd: string;
  LPaciente, LHoraAgd, LMensagemNotif: string;
  LAfetados: TJSONArray;
  LItem: TJSONObject;
begin
  if AId <= 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Bloco de agenda invalido');

  LMotivoLimpo := Trim(AMotivo);
  if Length(LMotivoLimpo) > 200 then
    raise EAgendaDisponibilidadeValidacao.Create('Motivo deve possuir no maximo 200 caracteres');

  LCancelados := 0;
  LNotifs := 0;
  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LConn.StartTransaction;
      try
        LQuery.SQL.Text :=
          'SELECT ADI_PROFISSIONAL_ID, ADI_DATA, ADI_HORA_INICIO, ADI_HORA_FIM, ' +
          'ADI_CIDADE, ADI_UF, ADI_STATUS ' +
          'FROM AGENDA_DISPONIBILIDADE WHERE ADI_ID = :ID';
        LQuery.ParamByName('ID').AsInteger := AId;
        LQuery.Open;

        if LQuery.IsEmpty then
          raise EAgendaDisponibilidadeNaoEncontrada.Create('Bloco de disponibilidade nao encontrado');

        LStatus := LowerCase(Trim(LQuery.FieldByName('ADI_STATUS').AsString));
        if LStatus <> 'aberta' then
          raise EAgendaDisponibilidadeValidacao.Create('Este periodo ja foi cancelado');

        LProfId := LQuery.FieldByName('ADI_PROFISSIONAL_ID').AsInteger;
        LData := DateOf(LQuery.FieldByName('ADI_DATA').AsDateTime);
        LHoraIni := Trim(LQuery.FieldByName('ADI_HORA_INICIO').AsString);
        LHoraFim := Trim(LQuery.FieldByName('ADI_HORA_FIM').AsString);
        LCidade := Trim(LQuery.FieldByName('ADI_CIDADE').AsString);
        LUf := Trim(LQuery.FieldByName('ADI_UF').AsString);

        LAfetados := ListarAgendamentosAfetados(
          LQuery, LProfId, MontarTimestamp(LData, LHoraIni), MontarTimestamp(LData, LHoraFim));
        try
          if TemEmAtendimento(LAfetados) then
            raise EAgendaDisponibilidadeValidacao.Create(
              'Existe atendimento em andamento neste periodo. Finalize-o antes de cancelar o bloco.');

          LQuery.Close;
          LQuery.SQL.Text := 'UPDATE AGENDA_DISPONIBILIDADE SET ADI_STATUS = ''cancelada'' WHERE ADI_ID = :ID';
          LQuery.ParamByName('ID').AsInteger := AId;
          LQuery.ExecSQL;

          LMotivoAgd := Format('Agenda em %s/%s cancelada pela profissional', [LCidade, LUf]);
          if LMotivoLimpo <> '' then
            LMotivoAgd := LMotivoAgd + ': ' + LMotivoLimpo;
          if Length(LMotivoAgd) > 255 then
            LMotivoAgd := Copy(LMotivoAgd, 1, 255);

          LQuery.SQL.Text := 'SELECT COALESCE(MAX(NPA_ID), 0) AS MAX_ID FROM NOTIFICACOES_PARCEIRO';
          LQuery.Open;
          LProxNotifId := LQuery.FieldByName('MAX_ID').AsInteger + 1;
          LQuery.Close;

          for I := 0 to LAfetados.Count - 1 do
          begin
            LItem := LAfetados.Items[I] as TJSONObject;
            LAgdId := LItem.GetValue<Integer>('id', 0);
            LParceriaId := LItem.GetValue<Integer>('parceria_id', 0);
            LPaciente := LItem.GetValue<string>('paciente', '');
            LHoraAgd := LItem.GetValue<string>('hora_inicio', '');

            LQuery.SQL.Text :=
              'UPDATE AGENDAMENTOS SET AGD_STATUS = ''cancelada'', AGD_MOTIVO_CANCELAMENTO = :MOTIVO ' +
              'WHERE AGD_ID = :AGD_ID';
            LQuery.ParamByName('MOTIVO').AsString := LMotivoAgd;
            LQuery.ParamByName('AGD_ID').AsInteger := LAgdId;
            LQuery.ExecSQL;
            Inc(LCancelados);

            if LParceriaId > 0 then
            begin
              LMensagemNotif := Format(
                'O agendamento de %s em %s as %s foi cancelado automaticamente porque a profissional cancelou a agenda em %s/%s.',
                [LPaciente, FormatDateTime('dd/mm/yyyy', LData), LHoraAgd, LCidade, LUf]);
              if LMotivoLimpo <> '' then
                LMensagemNotif := LMensagemNotif + ' Motivo: ' + LMotivoLimpo;
              if Length(LMensagemNotif) > 1000 then
                LMensagemNotif := Copy(LMensagemNotif, 1, 1000);

              LQuery.SQL.Text :=
                'INSERT INTO NOTIFICACOES_PARCEIRO ' +
                '(NPA_ID, NPA_PARCERIA_ID, NPA_TIPO, NPA_NIVEL, NPA_TITULO, NPA_MENSAGEM, ' +
                'NPA_AGENDAMENTO_ID, NPA_DISPONIBILIDADE_ID, NPA_CRIADA_EM, NPA_LIDA_POR_USUARIO_ID) ' +
                'VALUES (:ID, :PARCERIA_ID, :TIPO, :NIVEL, :TITULO, :MENSAGEM, :AGD_ID, :ADI_ID, :CRIADA_EM, 0)';
              LQuery.ParamByName('ID').AsInteger := LProxNotifId;
              LQuery.ParamByName('PARCERIA_ID').AsInteger := LParceriaId;
              LQuery.ParamByName('TIPO').AsString := 'cancelamento_bloco';
              LQuery.ParamByName('NIVEL').AsString := 'critico';
              LQuery.ParamByName('TITULO').AsString := 'URGENTE: Agendamento cancelado pela clinica';
              LQuery.ParamByName('MENSAGEM').AsString := LMensagemNotif;
              LQuery.ParamByName('AGD_ID').AsInteger := LAgdId;
              LQuery.ParamByName('ADI_ID').AsInteger := AId;
              LQuery.ParamByName('CRIADA_EM').AsDateTime := TConstants.AgoraClinica;
              LQuery.ExecSQL;

              Inc(LProxNotifId);
              Inc(LNotifs);
            end;
          end;

          LConn.Commit;
        finally
          LAfetados.Free;
        end;
      except
        if LConn.InTransaction then
          LConn.Rollback;
        raise;
      end;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;

  Result := TJSONObject.Create;
  Result.AddPair('id', TJSONNumber.Create(AId));
  Result.AddPair('status', 'cancelada');
  Result.AddPair('agendamentos_cancelados', TJSONNumber.Create(LCancelados));
  Result.AddPair('notificacoes_geradas', TJSONNumber.Create(LNotifs));
end;

procedure ValidarDadosPausaBloco(AQuery: TFDQuery; AId: Integer; const ADados: TJSONObject;
  out AProfId: Integer; out AData: TDate; out ACidade, LUf, LHoraIni, LHoraFim: string);
var
  LStatus, LBlocoIni, LBlocoFim: string;
  LMinIni, LMinFim, LMinBlocoIni, LMinBlocoFim: Integer;
begin
  if (AId <= 0) or (not Assigned(ADados)) then
    raise EAgendaDisponibilidadeValidacao.Create('Dados da pausa invalidos');

  LHoraIni := TextoJSON(ADados, 'hora_inicio');
  LHoraFim := TextoJSON(ADados, 'hora_fim');
  LMinIni := ValidarHoraHHMM(LHoraIni);
  LMinFim := ValidarHoraHHMM(LHoraFim);
  if LMinFim <= LMinIni then
    raise EAgendaDisponibilidadeValidacao.Create('Horario fim da pausa deve ser maior que o inicio');

  AQuery.Close;
  AQuery.SQL.Text :=
    'SELECT ADI_PROFISSIONAL_ID, ADI_DATA, ADI_HORA_INICIO, ADI_HORA_FIM, ' +
    'ADI_CIDADE, ADI_UF, ADI_STATUS ' +
    'FROM AGENDA_DISPONIBILIDADE WHERE ADI_ID = :ID';
  AQuery.ParamByName('ID').AsInteger := AId;
  AQuery.Open;

  if AQuery.IsEmpty then
    raise EAgendaDisponibilidadeNaoEncontrada.Create('Bloco de disponibilidade nao encontrado');

  LStatus := LowerCase(Trim(AQuery.FieldByName('ADI_STATUS').AsString));
  if LStatus <> 'aberta' then
    raise EAgendaDisponibilidadeValidacao.Create('Nao e possivel adicionar pausa em um periodo cancelado');

  AProfId := AQuery.FieldByName('ADI_PROFISSIONAL_ID').AsInteger;
  AData := DateOf(AQuery.FieldByName('ADI_DATA').AsDateTime);
  LBlocoIni := Trim(AQuery.FieldByName('ADI_HORA_INICIO').AsString);
  LBlocoFim := Trim(AQuery.FieldByName('ADI_HORA_FIM').AsString);
  ACidade := Trim(AQuery.FieldByName('ADI_CIDADE').AsString);
  LUf := Trim(AQuery.FieldByName('ADI_UF').AsString);

  LMinBlocoIni := ValidarHoraHHMM(LBlocoIni);
  LMinBlocoFim := ValidarHoraHHMM(LBlocoFim);
  if (LMinIni < LMinBlocoIni) or (LMinFim > LMinBlocoFim) then
    raise EAgendaDisponibilidadeValidacao.Create(Format(
      'A pausa deve estar dentro do periodo aberto (%s as %s)', [LBlocoIni, LBlocoFim]));

  AQuery.Close;
  AQuery.SQL.Text :=
    'SELECT COUNT(*) AS TOTAL FROM AGENDA_DISPONIBILIDADE_PAUSAS ' +
    'WHERE ADP_DISPONIBILIDADE_ID = :ID AND ADP_ATIVO = 1 ' +
    '  AND (:INICIO < ADP_HORA_FIM AND :FIM > ADP_HORA_INICIO)';
  AQuery.ParamByName('ID').AsInteger := AId;
  AQuery.ParamByName('INICIO').AsString := LHoraIni;
  AQuery.ParamByName('FIM').AsString := LHoraFim;
  AQuery.Open;
  if AQuery.FieldByName('TOTAL').AsInteger > 0 then
    raise EAgendaDisponibilidadeValidacao.Create('Ja existe uma pausa sobreposta neste intervalo');
end;

class function TAgendaDisponibilidadeService.ImpactoPausa(AId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LIndiceConexao, LProfId: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LData: TDate;
  LCidade, LUf, LHoraIni, LHoraFim: string;
  LAfetados: TJSONArray;
begin
  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      ValidarDadosPausaBloco(LQuery, AId, ADados, LProfId, LData, LCidade, LUf, LHoraIni, LHoraFim);
      LAfetados := ListarAgendamentosAfetados(
        LQuery, LProfId, MontarTimestamp(LData, LHoraIni), MontarTimestamp(LData, LHoraFim));

      Result := TJSONObject.Create;
      Result.AddPair('disponibilidade_id', TJSONNumber.Create(AId));
      Result.AddPair('hora_inicio', LHoraIni);
      Result.AddPair('hora_fim', LHoraFim);
      Result.AddPair('total_afetados', TJSONNumber.Create(LAfetados.Count));
      Result.AddPair('tem_em_atendimento', TJSONBool.Create(TemEmAtendimento(LAfetados)));
      Result.AddPair('agendamentos', LAfetados);
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;
end;

class function TAgendaDisponibilidadeService.CriarPausa(AId, AUsuarioId: Integer;
  const ADados: TJSONObject): TJSONObject;
var
  LIndiceConexao, LProfId, LPausaId, LProxNotifId, I, LAgdId, LParceriaId: Integer;
  LCancelados, LNotifs: Integer;
  LConn: TFDConnection;
  LQuery: TFDQuery;
  LData: TDate;
  LCidade, LUf, LHoraIni, LHoraFim, LMotivo, LMotivoAgd, LPaciente, LHoraAgd, LMensagemNotif: string;
  LConfirmarCancelamento: Boolean;
  LAfetados: TJSONArray;
  LItem, LPausaObj: TJSONObject;
begin
  LMotivo := TextoJSON(ADados, 'motivo');
  if Length(LMotivo) > 200 then
    raise EAgendaDisponibilidadeValidacao.Create('Motivo da pausa deve possuir no maximo 200 caracteres');
  LConfirmarCancelamento := BoolJSON(ADados, 'confirmar_cancelamento', False);

  LPausaId := 0;
  LCancelados := 0;
  LNotifs := 0;

  LIndiceConexao := TDatabase.Connection.Connected;
  try
    LConn := TFDConnection(TDatabase.Connection.GetListaConexoes[LIndiceConexao]);
    LQuery := TFDQuery.Create(nil);
    try
      LQuery.Connection := LConn;
      LConn.StartTransaction;
      try
        ValidarDadosPausaBloco(LQuery, AId, ADados, LProfId, LData, LCidade, LUf, LHoraIni, LHoraFim);
        LAfetados := ListarAgendamentosAfetados(
          LQuery, LProfId, MontarTimestamp(LData, LHoraIni), MontarTimestamp(LData, LHoraFim));
        try
          if TemEmAtendimento(LAfetados) then
            raise EAgendaDisponibilidadeValidacao.Create(
              'Existe atendimento em andamento neste intervalo. Finalize-o antes de criar a pausa.');

          if (LAfetados.Count > 0) and (not LConfirmarCancelamento) then
            raise EAgendaDisponibilidadeValidacao.Create(
              'Existem agendamentos neste intervalo. Confirme o cancelamento automatico dos agendamentos afetados para criar a pausa.');

          LQuery.Close;
          LQuery.SQL.Text := 'SELECT COALESCE(MAX(ADP_ID), 0) + 1 AS NOVO_ID FROM AGENDA_DISPONIBILIDADE_PAUSAS';
          LQuery.Open;
          LPausaId := LQuery.FieldByName('NOVO_ID').AsInteger;
          LQuery.Close;

          LQuery.SQL.Text :=
            'INSERT INTO AGENDA_DISPONIBILIDADE_PAUSAS ' +
            '(ADP_ID, ADP_DISPONIBILIDADE_ID, ADP_HORA_INICIO, ADP_HORA_FIM, ADP_MOTIVO, ' +
            'ADP_ATIVO, ADP_CRIADO_POR, ADP_CRIADO_EM) ' +
            'VALUES (:ID, :ADI_ID, :INICIO, :FIM, :MOTIVO, 1, :CRIADO_POR, :CRIADO_EM)';
          LQuery.ParamByName('ID').AsInteger := LPausaId;
          LQuery.ParamByName('ADI_ID').AsInteger := AId;
          LQuery.ParamByName('INICIO').AsString := LHoraIni;
          LQuery.ParamByName('FIM').AsString := LHoraFim;
          LQuery.ParamByName('MOTIVO').AsString := LMotivo;
          LQuery.ParamByName('CRIADO_POR').AsInteger := AUsuarioId;
          LQuery.ParamByName('CRIADO_EM').AsDateTime := TConstants.AgoraClinica;
          LQuery.ExecSQL;

          if LAfetados.Count > 0 then
          begin
            LMotivoAgd := Format('Horario pausado pela profissional (%s as %s)', [LHoraIni, LHoraFim]);
            if LMotivo <> '' then
              LMotivoAgd := LMotivoAgd + ': ' + LMotivo;
            if Length(LMotivoAgd) > 255 then
              LMotivoAgd := Copy(LMotivoAgd, 1, 255);

            LQuery.SQL.Text := 'SELECT COALESCE(MAX(NPA_ID), 0) AS MAX_ID FROM NOTIFICACOES_PARCEIRO';
            LQuery.Open;
            LProxNotifId := LQuery.FieldByName('MAX_ID').AsInteger + 1;
            LQuery.Close;

            for I := 0 to LAfetados.Count - 1 do
            begin
              LItem := LAfetados.Items[I] as TJSONObject;
              LAgdId := LItem.GetValue<Integer>('id', 0);
              LParceriaId := LItem.GetValue<Integer>('parceria_id', 0);
              LPaciente := LItem.GetValue<string>('paciente', '');
              LHoraAgd := LItem.GetValue<string>('hora_inicio', '');

              LQuery.SQL.Text :=
                'UPDATE AGENDAMENTOS SET AGD_STATUS = ''cancelada'', AGD_MOTIVO_CANCELAMENTO = :MOTIVO ' +
                'WHERE AGD_ID = :AGD_ID';
              LQuery.ParamByName('MOTIVO').AsString := LMotivoAgd;
              LQuery.ParamByName('AGD_ID').AsInteger := LAgdId;
              LQuery.ExecSQL;
              Inc(LCancelados);

              if LParceriaId > 0 then
              begin
                LMensagemNotif := Format(
                  'O agendamento de %s em %s as %s (%s/%s) foi cancelado automaticamente devido a uma pausa (%s as %s) na agenda da profissional.',
                  [LPaciente, FormatDateTime('dd/mm/yyyy', LData), LHoraAgd, LCidade, LUf, LHoraIni, LHoraFim]);
                if LMotivo <> '' then
                  LMensagemNotif := LMensagemNotif + ' Motivo: ' + LMotivo;
                if Length(LMensagemNotif) > 1000 then
                  LMensagemNotif := Copy(LMensagemNotif, 1, 1000);

                LQuery.SQL.Text :=
                  'INSERT INTO NOTIFICACOES_PARCEIRO ' +
                  '(NPA_ID, NPA_PARCERIA_ID, NPA_TIPO, NPA_NIVEL, NPA_TITULO, NPA_MENSAGEM, ' +
                  'NPA_AGENDAMENTO_ID, NPA_DISPONIBILIDADE_ID, NPA_CRIADA_EM, NPA_LIDA_POR_USUARIO_ID) ' +
                  'VALUES (:ID, :PARCERIA_ID, :TIPO, :NIVEL, :TITULO, :MENSAGEM, :AGD_ID, :ADI_ID, :CRIADA_EM, 0)';
                LQuery.ParamByName('ID').AsInteger := LProxNotifId;
                LQuery.ParamByName('PARCERIA_ID').AsInteger := LParceriaId;
                LQuery.ParamByName('TIPO').AsString := 'pausa_criada';
                LQuery.ParamByName('NIVEL').AsString := 'critico';
                LQuery.ParamByName('TITULO').AsString := 'URGENTE: Agendamento cancelado por pausa na agenda';
                LQuery.ParamByName('MENSAGEM').AsString := LMensagemNotif;
                LQuery.ParamByName('AGD_ID').AsInteger := LAgdId;
                LQuery.ParamByName('ADI_ID').AsInteger := AId;
                LQuery.ParamByName('CRIADA_EM').AsDateTime := TConstants.AgoraClinica;
                LQuery.ExecSQL;

                Inc(LProxNotifId);
                Inc(LNotifs);
              end;
            end;
          end;

          LConn.Commit;
        finally
          LAfetados.Free;
        end;
      except
        if LConn.InTransaction then
          LConn.Rollback;
        raise;
      end;
    finally
      LQuery.Free;
    end;
  finally
    TDatabase.Connection.Disconnected(LIndiceConexao);
  end;

  LPausaObj := TJSONObject.Create;
  LPausaObj.AddPair('id', TJSONNumber.Create(LPausaId));
  LPausaObj.AddPair('hora_inicio', LHoraIni);
  LPausaObj.AddPair('hora_fim', LHoraFim);
  LPausaObj.AddPair('motivo', LMotivo);

  Result := TJSONObject.Create;
  Result.AddPair('pausa', LPausaObj);
  Result.AddPair('agendamentos_cancelados', TJSONNumber.Create(LCancelados));
  Result.AddPair('notificacoes_geradas', TJSONNumber.Create(LNotifs));
  Result.AddPair('disponibilidade', ObterPorId(AId));
end;

class function TAgendaDisponibilidadeService.RemoverPausa(AId, APausaId: Integer): TJSONObject;
var
  LQuery: iQuery;
begin
  if (AId <= 0) or (APausaId <= 0) then
    raise EAgendaDisponibilidadeValidacao.Create('Pausa invalida');

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT ADP_ID FROM AGENDA_DISPONIBILIDADE_PAUSAS ');
  LQuery.Add('WHERE ADP_ID = :PAUSA_ID AND ADP_DISPONIBILIDADE_ID = :ADI_ID AND ADP_ATIVO = 1');
  LQuery.AddParam('PAUSA_ID', APausaId);
  LQuery.AddParam('ADI_ID', AId);
  LQuery.Open;
  if LQuery.DataSet.IsEmpty then
    raise EAgendaDisponibilidadeNaoEncontrada.Create('Pausa nao encontrada');

  LQuery.Clear;
  LQuery.Add('UPDATE AGENDA_DISPONIBILIDADE_PAUSAS SET ADP_ATIVO = 0 ');
  LQuery.Add('WHERE ADP_ID = :PAUSA_ID AND ADP_DISPONIBILIDADE_ID = :ADI_ID');
  LQuery.AddParam('PAUSA_ID', APausaId);
  LQuery.AddParam('ADI_ID', AId);
  LQuery.ExecSQL;

  Result := ObterPorId(AId);
end;

end.
