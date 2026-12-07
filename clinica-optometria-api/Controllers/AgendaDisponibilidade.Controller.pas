unit AgendaDisponibilidade.Controller;

interface

uses
  Horse;

type
  TAgendaDisponibilidadeController = class
  public
    class procedure Registrar;
    class procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterPorId(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ImpactoCancelamento(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Cancelar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ImpactoPausa(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure CriarPausa(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure RemoverPausa(Req: THorseRequest; Res: THorseResponse; Next: TProc);
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  Horse.Commons,
  Autorizacao.Middleware,
  Autorizacao.Service,
  AgendaDisponibilidade.Service,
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
  if E is EAgendaDisponibilidadeNaoEncontrada then
    Res.Send<TJSONObject>(TResponseUtils.NotFound(E.Message))
      .Status(THTTPStatus.NotFound)
  else if E is EAgendaDisponibilidadeValidacao then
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

class procedure TAgendaDisponibilidadeController.Registrar;
begin
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Get('',
    AutorizarRota(PERM_AGENDA_CONSULTAR, Listar));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Get('/:id',
    AutorizarRota(PERM_AGENDA_CONSULTAR, ObterPorId));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Post('',
    AutorizarRota(PERM_AGENDA_ALTERAR, Criar));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Post('/:id/impacto-cancelamento',
    AutorizarRota(PERM_AGENDA_ALTERAR, ImpactoCancelamento));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Post('/:id/cancelar',
    AutorizarRota(PERM_AGENDA_ALTERAR, Cancelar));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Post('/:id/pausas/impacto',
    AutorizarRota(PERM_AGENDA_ALTERAR, ImpactoPausa));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Post('/:id/pausas',
    AutorizarRota(PERM_AGENDA_ALTERAR, CriarPausa));
  THorse.Group.Prefix('/v1/agenda/disponibilidades').Delete('/:id/pausas/:pausa_id',
    AutorizarRota(PERM_AGENDA_ALTERAR, RemoverPausa));
end;

class procedure TAgendaDisponibilidadeController.Listar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LIncluirCanceladas: Boolean;
begin
  try
    LIncluirCanceladas := SameText(Trim(QueryParam(Req, 'incluir_canceladas')), 'true') or
      (Trim(QueryParam(Req, 'incluir_canceladas')) = '1');
    Res.Send<TJSONObject>(TResponseUtils.Success('Disponibilidades listadas com sucesso',
      TAgendaDisponibilidadeService.Listar(
        QueryParam(Req, 'inicio'),
        QueryParam(Req, 'fim'),
        QueryParam(Req, 'profissional_id'),
        LIncluirCanceladas)))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.Listar');
  end;
end;

class procedure TAgendaDisponibilidadeController.ObterPorId(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Disponibilidade encontrada',
      TAgendaDisponibilidadeService.ObterPorId(ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.ObterPorId');
  end;
end;

class procedure TAgendaDisponibilidadeController.Criar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Agenda aberta com sucesso',
      TAgendaDisponibilidadeService.Criar(
        UsuarioIdAutenticado(Req),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.Created);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.Criar');
  end;
end;

class procedure TAgendaDisponibilidadeController.ImpactoCancelamento(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Impacto calculado com sucesso',
      TAgendaDisponibilidadeService.ImpactoCancelamento(ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.ImpactoCancelamento');
  end;
end;

class procedure TAgendaDisponibilidadeController.Cancelar(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LBody: TJSONObject;
  LMotivo: string;
begin
  try
    LBody := TResponseUtils.BodyAsJSONObject(Req);
    if Assigned(LBody) then
      LMotivo := Trim(LBody.GetValue<string>('motivo', ''))
    else
      LMotivo := '';

    Res.Send<TJSONObject>(TResponseUtils.Success('Periodo cancelado com sucesso',
      TAgendaDisponibilidadeService.Cancelar(
        ParamInt(Req, 'id'),
        UsuarioIdAutenticado(Req),
        LMotivo)))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.Cancelar');
  end;
end;

class procedure TAgendaDisponibilidadeController.ImpactoPausa(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Impacto da pausa calculado com sucesso',
      TAgendaDisponibilidadeService.ImpactoPausa(
        ParamInt(Req, 'id'),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.ImpactoPausa');
  end;
end;

class procedure TAgendaDisponibilidadeController.CriarPausa(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Pausa criada com sucesso',
      TAgendaDisponibilidadeService.CriarPausa(
        ParamInt(Req, 'id'),
        UsuarioIdAutenticado(Req),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.Created);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.CriarPausa');
  end;
end;

class procedure TAgendaDisponibilidadeController.RemoverPausa(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Pausa removida com sucesso',
      TAgendaDisponibilidadeService.RemoverPausa(
        ParamInt(Req, 'id'),
        ParamInt(Req, 'pausa_id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'AgendaDisponibilidadeController.RemoverPausa');
  end;
end;

end.
