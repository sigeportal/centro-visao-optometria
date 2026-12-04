unit ParceriaPortalAdmin.Controller;

interface

uses
  Horse;

type
  TParceriaPortalAdminController = class
  public
    class procedure Registrar;
    class procedure ObterPortal(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure SalvarPortal(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarUsuarios(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure CriarUsuario(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure AtualizarUsuario(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure DefinirUsuarioAtivo(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure RedefinirSenhaUsuario(Req: THorseRequest; Res: THorseResponse; Next: TProc);
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  Horse.Commons,
  Autorizacao.Middleware,
  Autorizacao.Service,
  ParceriaPortalAdmin.Service,
  Correlation.Middleware,
  Response.Utils,
  Logger.Utils;

function ParamInt(Req: THorseRequest; const ANome: string): Integer;
begin
  Result := StrToIntDef(Req.Params.Items[ANome], 0);
end;

function AtivoDoBody(Req: THorseRequest): Boolean;
var
  LBody: TJSONObject;
  LValue: TJSONValue;
begin
  LBody := TResponseUtils.BodyAsJSONObject(Req);
  if not Assigned(LBody) then
    raise EParceriaPortalValidacao.Create('Payload invalido');
  LValue := LBody.GetValue('ativo');
  if (not Assigned(LValue)) or
     ((not SameText(LValue.Value, 'true')) and
      (not SameText(LValue.Value, 'false'))) then
    raise EParceriaPortalValidacao.Create('Campo ativo e obrigatorio');
  Result := SameText(LValue.Value, 'true');
end;

procedure EnviarErro(Req: THorseRequest; Res: THorseResponse; E: Exception; const AOrigem: string);
var
  LCorrelationId: string;
begin
  if E is EParceriaPortalNaoEncontrado then
    Res.Send<TJSONObject>(TResponseUtils.NotFound(E.Message)).Status(THTTPStatus.NotFound)
  else if E is EParceriaPortalValidacao then
    Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422))
      .Status(THTTPStatus.UnprocessableEntity)
  else
  begin
    LCorrelationId := ObterCorrelationId(Req);
    TLogger.Error(Format('[%s] %s', [LCorrelationId, AOrigem]), E);
    Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
      .Status(THTTPStatus.InternalServerError);
  end;
end;

class procedure TParceriaPortalAdminController.Registrar;
begin
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Get('/:id/portal',
    AutorizarRota(PERM_ADMINISTRAR, ObterPortal));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Put('/:id/portal',
    AutorizarRota(PERM_ADMINISTRAR, SalvarPortal));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Get('/:id/usuarios',
    AutorizarRota(PERM_ADMINISTRAR, ListarUsuarios));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Post('/:id/usuarios',
    AutorizarRota(PERM_ADMINISTRAR, CriarUsuario));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Put('/:id/usuarios/:usuario_id',
    AutorizarRota(PERM_ADMINISTRAR, AtualizarUsuario));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Patch('/:id/usuarios/:usuario_id/ativo',
    AutorizarRota(PERM_ADMINISTRAR, DefinirUsuarioAtivo));
  THorse.Group.Prefix('/v1/configuracoes/parcerias').Post('/:id/usuarios/:usuario_id/redefinir-senha',
    AutorizarRota(PERM_ADMINISTRAR, RedefinirSenhaUsuario));
end;

class procedure TParceriaPortalAdminController.ObterPortal(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Configuracao do portal carregada',
      TParceriaPortalAdminService.ObterConfigPortal(ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.ObterPortal');
  end;
end;

class procedure TParceriaPortalAdminController.SalvarPortal(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Configuracao do portal salva com sucesso',
      TParceriaPortalAdminService.SalvarConfigPortal(
        ParamInt(Req, 'id'),
        UsuarioIdAutenticado(Req),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.SalvarPortal');
  end;
end;

class procedure TParceriaPortalAdminController.ListarUsuarios(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Usuarios do parceiro listados com sucesso',
      TParceriaPortalAdminService.ListarUsuarios(ParamInt(Req, 'id'))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.ListarUsuarios');
  end;
end;

class procedure TParceriaPortalAdminController.CriarUsuario(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Usuario do parceiro criado com sucesso',
      TParceriaPortalAdminService.CriarUsuario(
        ParamInt(Req, 'id'),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.Created);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.CriarUsuario');
  end;
end;

class procedure TParceriaPortalAdminController.AtualizarUsuario(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Usuario do parceiro atualizado com sucesso',
      TParceriaPortalAdminService.AtualizarUsuario(
        ParamInt(Req, 'id'),
        ParamInt(Req, 'usuario_id'),
        TResponseUtils.BodyAsJSONObject(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.AtualizarUsuario');
  end;
end;

class procedure TParceriaPortalAdminController.DefinirUsuarioAtivo(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
begin
  try
    Res.Send<TJSONObject>(TResponseUtils.Success('Status do usuario atualizado',
      TParceriaPortalAdminService.DefinirUsuarioAtivo(
        ParamInt(Req, 'id'),
        ParamInt(Req, 'usuario_id'),
        AtivoDoBody(Req))))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.DefinirUsuarioAtivo');
  end;
end;

class procedure TParceriaPortalAdminController.RedefinirSenhaUsuario(Req: THorseRequest;
  Res: THorseResponse; Next: TProc);
var
  LData: TJSONObject;
begin
  try
    TParceriaPortalAdminService.RedefinirSenhaUsuario(
      ParamInt(Req, 'id'),
      ParamInt(Req, 'usuario_id'),
      TResponseUtils.BodyAsJSONObject(Req));
    LData := TJSONObject.Create;
    LData.AddPair('usuario_id', TJSONNumber.Create(ParamInt(Req, 'usuario_id')));
    Res.Send<TJSONObject>(TResponseUtils.Success('Senha redefinida com sucesso', LData))
      .Status(THTTPStatus.OK);
  except
    on E: Exception do
      EnviarErro(Req, Res, E, 'ParceriaPortalAdminController.RedefinirSenhaUsuario');
  end;
end;

end.
