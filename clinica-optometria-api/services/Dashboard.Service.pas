unit Dashboard.Service;

interface

uses
  System.JSON;

type
  TDashboardService = class
  private
    function QueryInteger(const ASql: string; const AParamName: string = '';
      const AParamValue: string = ''): Integer;
  public
    function Resumo: TJSONObject;
    function ProximasConsultas: TJSONArray;
    function Aniversariantes(const APeriodo: string = ''): TJSONArray;
    function ConsultasVencidas: TJSONArray;
    function Retornos: TJSONArray;
  end;

implementation

uses
  System.SysUtils,
  System.DateUtils,
  UnitConnection.Model.Interfaces,
  UnitDatabase,
  UnitConstants,
  Dataset.JSON.Utils;

function TDashboardService.QueryInteger(const ASql, AParamName, AParamValue: string): Integer;
var
  LQuery: iQuery;
begin
  Result := 0;
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add(ASql);
  if AParamName <> '' then
    LQuery.AddParam(AParamName, AParamValue);
  LQuery.Open;
  if not LQuery.DataSet.IsEmpty then
    Result := LQuery.DataSet.Fields[0].AsInteger;
end;

function TDashboardService.Resumo: TJSONObject;
var
  LHoje: TDate;
  LHojeStr: string;
  LAno, LMes, LDia: Word;
  LQuery: iQuery;
begin
  LHoje := TConstants.HojeClinica;
  LHojeStr := FormatDateTime('yyyy-mm-dd', LHoje);
  DecodeDate(LHoje, LAno, LMes, LDia);

  Result := TJSONObject.Create;
  try
    Result.AddPair('total_pacientes', TJSONNumber.Create(QueryInteger(
      'SELECT COUNT(*) FROM PACIENTES WHERE COALESCE(PAC_ATIVO, 1) = 1'
    )));
    Result.AddPair('agendamentos_hoje', TJSONNumber.Create(QueryInteger(
      'SELECT COUNT(*) FROM AGENDAMENTOS WHERE CAST(AGD_INICIO AS DATE) = CAST(:HOJE AS DATE)',
      'HOJE', LHojeStr
    )));
    Result.AddPair('consultas_realizadas_hoje', TJSONNumber.Create(QueryInteger(
      'SELECT COUNT(*) FROM CONSULTAS WHERE CAST(CON_DATA AS DATE) = CAST(:HOJE AS DATE) ' +
      'AND CON_STATUS IN (''realizada'', ''atendida'')',
      'HOJE', LHojeStr
    )));

    LQuery := TDatabase.Query;
    LQuery.Clear;
    LQuery.Add('SELECT COUNT(*) FROM CONSULTAS WHERE EXTRACT(YEAR FROM CON_DATA) = :ANO ');
    LQuery.Add('AND EXTRACT(MONTH FROM CON_DATA) = :MES');
    LQuery.AddParam('ANO', Integer(LAno));
    LQuery.AddParam('MES', Integer(LMes));
    LQuery.Open;
    if LQuery.DataSet.IsEmpty then
      Result.AddPair('consultas_mes', TJSONNumber.Create(0))
    else
      Result.AddPair('consultas_mes', TJSONNumber.Create(LQuery.DataSet.Fields[0].AsInteger));
  except
    Result.Free;
    raise;
  end;
end;

function TDashboardService.ProximasConsultas: TJSONArray;
var
  LQuery: iQuery;
  LAgoraStr: string;
begin
  LAgoraStr := FormatDateTime('yyyy-mm-dd hh:nn:ss', TConstants.AgoraClinica);
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 8 A.AGD_ID AS ID, P.PAC_NOME AS PACIENTE_NOME, ');
  LQuery.Add('A.AGD_PROFISSIONAL AS PROFISSIONAL_NOME, A.AGD_PROCEDIMENTO AS PROCEDIMENTO_NOME, ');
  LQuery.Add('A.AGD_INICIO AS DATA_HORA, ');
  LQuery.Add('A.AGD_STATUS AS STATUS ');
  LQuery.Add('FROM AGENDAMENTOS A ');
  LQuery.Add('JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ');
  LQuery.Add('WHERE A.AGD_INICIO >= CAST(:AGORA AS TIMESTAMP) ');
  LQuery.Add('AND A.AGD_STATUS IN (''agendada'', ''confirmada'', ''fila_espera'') ');
  LQuery.Add('ORDER BY A.AGD_INICIO');
  LQuery.AddParam('AGORA', LAgoraStr);
  LQuery.Open;
  Result := TDatasetJsonUtils.QueryToJSONArray(LQuery.DataSet);
end;

function TDashboardService.Aniversariantes(const APeriodo: string): TJSONArray;
var
  LQuery: iQuery;
  LAno, LMes, LDia: Word;
begin
  DecodeDate(TConstants.HojeClinica, LAno, LMes, LDia);
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT PAC_ID AS ID, PAC_NOME AS NOME, PAC_DATA_NASCIMENTO AS DATA_NASCIMENTO, ');
  LQuery.Add('PAC_CELULAR AS CELULAR ');
  LQuery.Add('FROM PACIENTES ');
  LQuery.Add('WHERE PAC_DATA_NASCIMENTO IS NOT NULL ');
  LQuery.Add('AND COALESCE(PAC_ATIVO, 1) = 1 ');
  LQuery.Add('AND EXTRACT(MONTH FROM PAC_DATA_NASCIMENTO) = :MES ');
  LQuery.AddParam('MES', Integer(LMes));
  if not SameText(APeriodo, 'mes') then
  begin
    LQuery.Add('AND EXTRACT(DAY FROM PAC_DATA_NASCIMENTO) = :DIA ');
    LQuery.AddParam('DIA', Integer(LDia));
  end;
  LQuery.Add('ORDER BY PAC_NOME');
  LQuery.Open;
  Result := TDatasetJsonUtils.QueryToJSONArray(LQuery.DataSet);
end;

function TDashboardService.Retornos: TJSONArray;
var
  LQuery: iQuery;
  LHoje: TDate;
  LHojeStr, LLimite15Str, LLimite30Str: string;
begin
  LHoje := TConstants.HojeClinica;
  LHojeStr := FormatDateTime('yyyy-mm-dd', LHoje);
  LLimite15Str := FormatDateTime('yyyy-mm-dd', IncDay(LHoje, 15));
  LLimite30Str := FormatDateTime('yyyy-mm-dd', IncDay(LHoje, 30));

  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT R.RET_ID AS ID, R.RET_CONSULTA_ID AS CONSULTA_ID, ');
  LQuery.Add('P.PAC_ID AS PACIENTE_ID, P.PAC_NOME AS PACIENTE_NOME, ');
  LQuery.Add('P.PAC_CPF AS CPF, P.PAC_CELULAR AS TELEFONE, ');
  LQuery.Add('C.CON_DATA AS CONSULTA_DATA, C.CON_PROFISSIONAL AS PROFISSIONAL, ');
  LQuery.Add('C.CON_PROCEDIMENTO AS PROCEDIMENTO, R.RET_TIPO AS TIPO, ');
  LQuery.Add('R.RET_DATA AS DATA_RETORNO, R.RET_MOTIVO AS MOTIVO, ');
  LQuery.Add('R.RET_OBSERVACAO AS OBSERVACAO, ');
  LQuery.Add('COALESCE(R.RET_TEM_RETORNO, 1) AS TEM_RETORNO, ');
  LQuery.Add('COALESCE(R.RET_TEM_NOVA_CONSULTA, 0) AS TEM_NOVA_CONSULTA, ');
  LQuery.Add('R.RET_NOVA_CONSULTA_DATA AS NOVA_CONSULTA_DATA, ');
  LQuery.Add('R.RET_NOVA_CONSULTA_MOTIVO AS NOVA_CONSULTA_MOTIVO, ');
  LQuery.Add('R.RET_NOVA_CONSULTA_OBSERVACAO AS NOVA_CONSULTA_OBSERVACAO, ');
  LQuery.Add('CASE WHEN R.RET_DATA IS NULL THEN '''' ');
  LQuery.Add('WHEN R.RET_DATA < CAST(:HOJE AS DATE) THEN ''vencido'' ');
  LQuery.Add('WHEN R.RET_DATA <= CAST(:LIMITE_15 AS DATE) THEN ''proximo'' ');
  LQuery.Add('ELSE ''programado'' END AS STATUS, ');
  LQuery.Add('CASE WHEN R.RET_NOVA_CONSULTA_DATA IS NULL THEN '''' ');
  LQuery.Add('WHEN R.RET_NOVA_CONSULTA_DATA < CAST(:HOJE AS DATE) THEN ''vencido'' ');
  LQuery.Add('WHEN R.RET_NOVA_CONSULTA_DATA <= CAST(:LIMITE_30 AS DATE) THEN ''proximo'' ');
  LQuery.Add('ELSE ''programado'' END AS NOVA_CONSULTA_STATUS ');
  LQuery.Add('FROM RETORNOS_CONSULTA R ');
  LQuery.Add('JOIN CONSULTAS C ON C.CON_ID = R.RET_CONSULTA_ID ');
  LQuery.Add('JOIN PACIENTES P ON P.PAC_ID = C.CON_PACIENTE_ID ');
  LQuery.Add('WHERE (R.RET_DATA IS NOT NULL AND (R.RET_TEM_RETORNO = 1 OR R.RET_TEM_RETORNO IS NULL)) ');
  LQuery.Add('   OR (R.RET_NOVA_CONSULTA_DATA IS NOT NULL AND R.RET_TEM_NOVA_CONSULTA = 1) ');
  LQuery.Add('ORDER BY COALESCE(R.RET_DATA, R.RET_NOVA_CONSULTA_DATA), R.RET_ID');
  LQuery.AddParam('HOJE', LHojeStr);
  LQuery.AddParam('LIMITE_15', LLimite15Str);
  LQuery.AddParam('LIMITE_30', LLimite30Str);
  LQuery.Open;
  Result := TDatasetJsonUtils.QueryToJSONArray(LQuery.DataSet);
end;

function TDashboardService.ConsultasVencidas: TJSONArray;
var
  LQuery: iQuery;
  LAgoraStr: string;
begin
  LAgoraStr := FormatDateTime('yyyy-mm-dd hh:nn:ss', TConstants.AgoraClinica);
  LQuery := TDatabase.Query;
  LQuery.Clear;
  LQuery.Add('SELECT FIRST 8 A.AGD_ID AS ID, P.PAC_NOME AS PACIENTE_NOME, ');
  LQuery.Add('A.AGD_PROFISSIONAL AS PROFISSIONAL_NOME, A.AGD_PROCEDIMENTO AS PROCEDIMENTO_NOME, ');
  LQuery.Add('A.AGD_INICIO AS DATA_HORA, ');
  LQuery.Add('A.AGD_STATUS AS STATUS ');
  LQuery.Add('FROM AGENDAMENTOS A ');
  LQuery.Add('JOIN PACIENTES P ON P.PAC_ID = A.AGD_PACIENTE_ID ');
  LQuery.Add('WHERE A.AGD_INICIO < CAST(:AGORA AS TIMESTAMP) ');
  LQuery.Add('AND A.AGD_STATUS IN (''agendada'', ''confirmada'', ''fila_espera'') ');
  LQuery.Add('ORDER BY A.AGD_INICIO DESC');
  LQuery.AddParam('AGORA', LAgoraStr);
  LQuery.Open;
  Result := TDatasetJsonUtils.QueryToJSONArray(LQuery.DataSet);
end;

end.
