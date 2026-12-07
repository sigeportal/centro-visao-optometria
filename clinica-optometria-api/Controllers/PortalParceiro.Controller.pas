unit PortalParceiro.Controller;

interface

uses
  Horse;

type
  TPortalParceiroController = class
  public
    class procedure Registrar;
    class procedure Login(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterSessao(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarNotificacoes(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure MarcarNotificacaoCiente(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure MarcarTodasCiente(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarDatasDisponiveis(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarHorarios(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure BuscarPacientePorCPF(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure CadastrarPaciente(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure CriarAgendamento(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterAgendamento(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarAgendamentos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure AtualizarAgendamento(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure CancelarAgendamento(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterReceitaOculos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarClientes(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarAgendamentosPaciente(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterRelatorios(Req: THorseRequest; Res: THorseResponse; Next: TProc);
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  Horse.Commons,
  PortalParceiro.Middleware,
  PortalParceiro.Service,
  Correlation.Middleware,
  Response.Utils,
  Logger.Utils;

function QueryParam(Req: THorseRequest; const ANome: string): string;
begin
  Result := '';
  Req.Query.TryGetValue(ANome, Result);
end;

function ParamInt(Req: THorseRequest; const ANome: string): Integer;
begin
  Result := StrToIntDef(Req.Params.Items[ANome], 0);
end;

procedure EnviarErro(Req: THorseRequest; Res: THorseResponse; E: Exception;
  const AOrigem: string);
var
  LCorrelationId: string;
begin
  if E is EPortalParceiroNaoAutorizado then
    Res.Send<TJSONObject>(TResponseUtils.Unauthorized(E.Message))
      .Status(THTTPStatus.Unauthorized)
  else if E is EPortalParceiroProibido then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 403))
      .Status(THTTPStatus.Forbidden)
  else if E is EPortalParceiroNaoEncontrado then
    Res.Send<TJSONObject>(TResponseUtils.NotFound(E.Message))
      .Status(THTTPStatus.NotFound)
  else if E is EPortalParceiroConflito then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 409))
      .Status(THTTPStatus.Conflict)
  else if E is EPortalParceiroValidacao then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422))
      .Status(THTTPStatus.UnprocessableEntity)
  else
  begin
    LCorrelationId := ObterCorrelationId(Req);
    TLogger.Error(Format('[%s] %s', [LCorrelationId, AOrigem]), E);
    Res.Send<TJSONObject>(
      TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
      .Status(THTTPStatus.InternalServerError);
  end;
end;

class procedure TPortalParceiroController.Registrar;
begin
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/auth/login', Login);
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/auth/me',
    AutorizarPortalParceiro('', ObterSessao));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/notificacoes',
    AutorizarPortalParceiro('', ListarNotificacoes));
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/notificacoes/ciente-todas',
    AutorizarPortalParceiro('', MarcarTodasCiente));
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/notificacoes/:id/ciente',
    AutorizarPortalParceiro('', MarcarNotificacaoCiente));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/agenda/datas-disponiveis',
    AutorizarPortalParceiro('', ListarDatasDisponiveis));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/agenda/horarios',
    AutorizarPortalParceiro('', ListarHorarios));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/pacientes/buscar-cpf',
    AutorizarPortalParceiro('', BuscarPacientePorCPF));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/pacientes/:id/agendamentos',
    AutorizarPortalParceiro('', ListarAgendamentosPaciente));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/pacientes',
    AutorizarPortalParceiro('', ListarClientes));
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/pacientes',
    AutorizarPortalParceiro('', CadastrarPaciente));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/agendamentos',
    AutorizarPortalParceiro(PORTAL_PERM_VER_AGENDAMENTOS, ListarAgendamentos));
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/agendamentos',
    AutorizarPortalParceiro('', CriarAgendamento));
  THorse.Group.Prefix('/v1/portal-parceiro').Post('/agendamentos/:id/cancelar',
    AutorizarPortalParceiro(PORTAL_PERM_CANCELAR, CancelarAgendamento));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/agendamentos/:id/receita-oculos',
    AutorizarPortalParceiro('', ObterReceitaOculos));
  THorse.Group.Prefix('/v1/portal-parceiro').Put('/agendamentos/:id',
    AutorizarPortalParceiro(PORTAL_PERM_EDITAR, AtualizarAgendamento));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/agendamentos/:id',
    AutorizarPortalParceiro('', ObterAgendamento));
  THorse.Group.Prefix('/v1/portal-parceiro').Get('/relatorios',
    AutorizarPortalParceiro(PORTAL_PERM_VER_RELATORIOS, ObterRelatorios));
end;

class procedure TPortalParceiroController.Login(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LBody: TJSONObject;
  LLogin, LSenha: string;
begin
  try
    LBody := TResponseUtils.BodyAsJSONObject(Req);
    if not Assigned(LBody) then
      raise EPortalParceiroValidacao.Create('Payload invalido');

    LLogin := LBody.GetValue<string>('login', LBody.GetValue<string>('username', ''));
    LSenha := LBody.GetValue<string>('senha', LBody.GetValue<string>('password', ''));

    Res.Send<TJSONObject>(TResponseUtils.Success('Login realizado com sucesso',
      TPortalParceiroService.Login(LLogin, LSenha)))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.Login');
  end;
end;

class procedure TPortalParceiroController.ObterSessao(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Sessao carregada com sucesso',
      TPortalParceiroService.ObterSessao(
        ParceiroUsuarioIdAutenticado(Req),
        ParceriaIdAutenticada(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ObterSessao');
  end;
end;

class procedure TPortalParceiroController.ListarNotificacoes(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Notificacoes listadas com sucesso',
      TPortalParceiroService.ListarNotificacoes(ParceriaIdAutenticada(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarNotificacoes');
  end;
end;

class procedure TPortalParceiroController.MarcarNotificacaoCiente(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LData: TJSONObject;
begin
  try
    TPortalParceiroService.MarcarNotificacaoCiente(
      ParceriaIdAutenticada(Req),
      ParceiroUsuarioIdAutenticado(Req),
      ParamInt(Req, 'id'));
    LData := TJSONObject.Create;
    LData.AddPair('ok', TJSONBool.Create(True));
    Res.Send<TJSONObject>(TResponseUtils.Success('Ciencia registrada com sucesso', LData))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.MarcarNotificacaoCiente');
  end;
end;

class procedure TPortalParceiroController.MarcarTodasCiente(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LData: TJSONObject;
begin
  try
    TPortalParceiroService.MarcarTodasNotificacoesCiente(
      ParceriaIdAutenticada(Req),
      ParceiroUsuarioIdAutenticado(Req));
    LData := TJSONObject.Create;
    LData.AddPair('ok', TJSONBool.Create(True));
    Res.Send<TJSONObject>(TResponseUtils.Success('Todas as notificacoes marcadas como cientes', LData))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.MarcarTodasCiente');
  end;
end;

class procedure TPortalParceiroController.ListarDatasDisponiveis(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Datas disponiveis listadas com sucesso',
      TPortalParceiroService.ListarDatasDisponiveis(
        ParceriaIdAutenticada(Req),
        StrToIntDef(QueryParam(Req, 'profissional_id'), 0),
        StrToIntDef(QueryParam(Req, 'procedimento_id'), 0),
        QueryParam(Req, 'mes'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarDatasDisponiveis');
  end;
end;

class procedure TPortalParceiroController.ListarHorarios(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Horarios listados com sucesso',
      TPortalParceiroService.ListarHorarios(
        ParceriaIdAutenticada(Req),
        StrToIntDef(QueryParam(Req, 'profissional_id'), 0),
        StrToIntDef(QueryParam(Req, 'procedimento_id'), 0),
        QueryParam(Req, 'data'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarHorarios');
  end;
end;

class procedure TPortalParceiroController.BuscarPacientePorCPF(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Consulta de CPF realizada com sucesso',
      TPortalParceiroService.BuscarPacientePorCPF(QueryParam(Req, 'cpf'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.BuscarPacientePorCPF');
  end;
end;

class procedure TPortalParceiroController.CadastrarPaciente(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Paciente registrado com sucesso',
      TPortalParceiroService.CadastrarPaciente(
        ParceriaIdAutenticada(Req),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.Created);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.CadastrarPaciente');
  end;
end;

class procedure TPortalParceiroController.CriarAgendamento(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agendamento criado com sucesso',
      TPortalParceiroService.CriarAgendamento(
        ParceriaIdAutenticada(Req),
        ParceiroUsuarioIdAutenticado(Req),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.Created);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.CriarAgendamento');
  end;
end;

class procedure TPortalParceiroController.ObterAgendamento(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agendamento carregado com sucesso',
      TPortalParceiroService.ObterAgendamento(
        ParceriaIdAutenticada(Req),
        ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ObterAgendamento');
  end;
end;

class procedure TPortalParceiroController.ListarAgendamentos(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agendamentos listados com sucesso',
      TPortalParceiroService.ListarAgendamentos(
        ParceriaIdAutenticada(Req),
        QueryParam(Req, 'inicio'),
        QueryParam(Req, 'fim'),
        QueryParam(Req, 'status'),
        QueryParam(Req, 'busca'),
        StrToIntDef(QueryParam(Req, 'paciente_id'), 0))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarAgendamentos');
  end;
end;

class procedure TPortalParceiroController.AtualizarAgendamento(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agendamento atualizado com sucesso',
      TPortalParceiroService.AtualizarAgendamento(
        ParceriaIdAutenticada(Req),
        ParamInt(Req, 'id'),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.AtualizarAgendamento');
  end;
end;

class procedure TPortalParceiroController.CancelarAgendamento(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agendamento cancelado com sucesso',
      TPortalParceiroService.CancelarAgendamento(
        ParceriaIdAutenticada(Req),
        ParamInt(Req, 'id'),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.CancelarAgendamento');
  end;
end;

class procedure TPortalParceiroController.ObterReceitaOculos(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Receita de oculos carregada com sucesso',
      TPortalParceiroService.ObterReceitaOculos(
        ParceriaIdAutenticada(Req),
        ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ObterReceitaOculos');
  end;
end;

class procedure TPortalParceiroController.ListarClientes(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Clientes listados com sucesso',
      TPortalParceiroService.ListarClientes(
        ParceriaIdAutenticada(Req),
        QueryParam(Req, 'busca'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarClientes');
  end;
end;

class procedure TPortalParceiroController.ListarAgendamentosPaciente(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Historico do cliente na parceria carregado com sucesso',
      TPortalParceiroService.ListarAgendamentos(
        ParceriaIdAutenticada(Req),
        '', '', '', '',
        ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ListarAgendamentosPaciente');
  end;
end;

class procedure TPortalParceiroController.ObterRelatorios(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Relatorio operacional gerado com sucesso',
      TPortalParceiroService.ObterRelatorios(
        ParceriaIdAutenticada(Req),
        QueryParam(Req, 'inicio'),
        QueryParam(Req, 'fim'),
        QueryParam(Req, 'status'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'PortalParceiroController.ObterRelatorios');
  end;
end;

end.
