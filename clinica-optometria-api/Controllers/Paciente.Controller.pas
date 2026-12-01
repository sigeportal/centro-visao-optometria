unit Paciente.Controller;

interface

uses
  Horse;

type
  TPacienteController = class
  public
    class procedure Registrar;
    class procedure Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarOrigens(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterPorId(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Atualizar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure AtualizarAtivo(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure Excluir(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarAnamneses(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarConsultas(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarPrescricoes(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarRetornos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarFinanceiro(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ListarDocumentos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure ObterFoto(Req: THorseRequest; Res: THorseResponse; Next: TProc);
    class procedure AtualizarFoto(Req: THorseRequest; Res: THorseResponse; Next: TProc);
  end;

  TPacienteRequest = class
  private
    Fnome: string;
    Fcpf: string;
    Fcidade: string;
    Femail: string;
    Fcelular: string;
    Fativo: Boolean;
  published
    property nome: string read Fnome write Fnome;
    property cpf: string read Fcpf write Fcpf;
    property cidade: string read Fcidade write Fcidade;
    property email: string read Femail write Femail;
    property celular: string read Fcelular write Fcelular;
    property ativo: Boolean read Fativo write Fativo;
  end;

  TPacienteResponse = class
  private
    Fid: Integer;
    Fnome: string;
    Fcpf: string;
    Fcidade: string;
    Fativo: Integer;
  published
    property id: Integer read Fid write Fid;
    property nome: string read Fnome write Fnome;
    property cpf: string read Fcpf write Fcpf;
    property cidade: string read Fcidade write Fcidade;
    property ativo: Integer read Fativo write Fativo;
  end;

  TPacienteIdResponse = class
  private
    Fid: Integer;
  published
    property id: Integer read Fid write Fid;
  end;

  TPacienteAtivoRequest = class
  private
    Fativo: Boolean;
  published
    property ativo: Boolean read Fativo write Fativo;
  end;

implementation

uses
  System.SysUtils,
  System.StrUtils,
  System.JSON,
  Horse.Commons,
  Horse.GBSwagger,
  Autorizacao.Middleware,
  Autorizacao.Service,
  Paciente.Service,
  OrigemPaciente.Service,
  Auditoria.Service,
  Correlation.Middleware,
  Response.Utils,
  Logger.Utils;

class procedure TPacienteController.Registrar;
begin
  THorse.Group.Prefix('/v1/pacientes').Get('', AutorizarRota(PERM_PACIENTE_CONSULTAR, Listar));
  THorse.Group.Prefix('/v1/pacientes').Get('/origens', AutorizarRota(PERM_PACIENTE_CONSULTAR, ListarOrigens));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id', AutorizarRota(PERM_PACIENTE_CONSULTAR, ObterPorId));
  THorse.Group.Prefix('/v1/pacientes').Post('', AutorizarRota(PERM_PACIENTE_ALTERAR, Criar));
  THorse.Group.Prefix('/v1/pacientes').Put('/:id', AutorizarRota(PERM_PACIENTE_ALTERAR, Atualizar));
  THorse.Group.Prefix('/v1/pacientes').Patch('/:id/ativo', AutorizarRota(PERM_PACIENTE_ALTERAR, AtualizarAtivo));
  THorse.Group.Prefix('/v1/pacientes').Delete('/:id', AutorizarRota(PERM_PACIENTE_EXCLUIR, Excluir));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/anamneses', AutorizarRota(PERM_CLINICO_CONSULTAR, ListarAnamneses));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/consultas', AutorizarRota(PERM_CONSULTA_RESUMO, ListarConsultas));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/prescricoes', AutorizarRota(PERM_CLINICO_CONSULTAR, ListarPrescricoes));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/retornos', AutorizarRota(PERM_CLINICO_CONSULTAR, ListarRetornos));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/financeiro', AutorizarRota(PERM_FINANCEIRO_CONSULTAR, ListarFinanceiro));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/documentos', AutorizarRota(PERM_CLINICO_CONSULTAR, ListarDocumentos));
  THorse.Group.Prefix('/v1/pacientes').Get('/:id/foto', ObterFoto);
  THorse.Group.Prefix('/v1/pacientes').Post('/:id/foto', AutorizarRota(PERM_PACIENTE_ALTERAR, AtualizarFoto));
end;

class procedure TPacienteController.Listar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LBusca: string;
  LStatus: string;
  LPage: Integer;
  LLimit: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LBusca := Req.Query.Items['busca'];
      LStatus := Req.Query.Items['status'];
      if Trim(LStatus) = '' then
        LStatus := Req.Query.Items['ativo'];
      LPage := StrToIntDef(Req.Query.Items['page'], 1);
      LLimit := StrToIntDef(Req.Query.Items['limit'], 10);
      Res.Send<TJSONObject>(
        TResponseUtils.Success('Pacientes listados com sucesso', Service.Listar(LBusca, LPage, LLimit, LStatus))
      ).Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.Listar']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarOrigens(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  LCorrelationId: string;
begin
  LCorrelationId := ObterCorrelationId(Req);
  try
    Res.Send<TJSONObject>(
      TResponseUtils.Success('Opcoes de origem listadas com sucesso', TOrigemPacienteService.ListarAtivas)
    ).Status(THTTPStatus.OK);
  except
    on E: Exception do
    begin
      TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarOrigens']), E);
      Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
        .Status(THTTPStatus.InternalServerError);
    end;
  end;
end;

class procedure TPacienteController.ObterPorId(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LObj: TJSONObject;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      LObj := Service.ObterPorId(LId);
      if not Assigned(LObj) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.NotFound('Paciente'))
          .Status(THTTPStatus.NotFound);
        Exit;
      end;

      TAuditoriaService.Registrar(Req, 'READ', 'PACIENTES', LId, 'Acesso ao prontuario');

      Res.Send<TJSONObject>(TResponseUtils.Success('Paciente encontrado', LObj))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ObterPorId']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.Criar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LBody, LData: TJSONObject;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LBody := TResponseUtils.BodyAsJSONObject(Req);
      if not Assigned(LBody) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('Payload invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      LId := Service.Criar(LBody);
      TAuditoriaService.Registrar(Req, 'CREATE', 'PACIENTES', LId, 'Cadastro de paciente');

      LData := TJSONObject.Create;
      LData.AddPair('id', TJSONNumber.Create(LId));
      Res.Send<TJSONObject>(TResponseUtils.Success('Paciente criado com sucesso', LData))
        .Status(THTTPStatus.Created);
    except
      on E: EPacienteValidacao do
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422))
          .Status(THTTPStatus.UnprocessableEntity);
      end;
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.Criar']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.Atualizar(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LBody, LData: TJSONObject;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      LBody := TResponseUtils.BodyAsJSONObject(Req);

      if (LId <= 0) or (not Assigned(LBody)) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('Dados invalidos', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      if not Service.Atualizar(LId, LBody) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.NotFound('Paciente'))
          .Status(THTTPStatus.NotFound);
        Exit;
      end;

      TAuditoriaService.Registrar(Req, 'UPDATE', 'PACIENTES', LId, 'Atualizacao cadastral');

      LData := TJSONObject.Create;
      LData.AddPair('id', TJSONNumber.Create(LId));
      Res.Send<TJSONObject>(TResponseUtils.Success('Paciente atualizado com sucesso', LData))
        .Status(THTTPStatus.OK);
    except
      on E: EPacienteValidacao do
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422))
          .Status(THTTPStatus.UnprocessableEntity);
      end;
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.Atualizar']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.AtualizarAtivo(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LBody, LData: TJSONObject;
  LAtivoValue: TJSONValue;
  LAtivo: Boolean;
  LId: Integer;
  LCorrelationId: string;
begin
  LCorrelationId := ObterCorrelationId(Req);
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      LBody := TResponseUtils.BodyAsJSONObject(Req);

      if (LId <= 0) or (not Assigned(LBody)) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('Dados invalidos', 422, LCorrelationId))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      LAtivoValue := LBody.GetValue('ativo');
      if (not Assigned(LAtivoValue)) or
        ((not SameText(LAtivoValue.Value, 'true')) and
         (not SameText(LAtivoValue.Value, 'false'))) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('Campo ativo e obrigatorio (true ou false)', 422, LCorrelationId))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      LAtivo := SameText(LAtivoValue.Value, 'true');
      LData := Service.DefinirAtivo(LId, LAtivo);
      if not Assigned(LData) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.NotFound('Paciente', LCorrelationId))
          .Status(THTTPStatus.NotFound);
        Exit;
      end;

      TAuditoriaService.Registrar(Req, 'UPDATE', 'PACIENTES', LId,
        IfThen(LAtivo, 'Reativacao de paciente', 'Inativacao de paciente'));

      Res.Send<TJSONObject>(TResponseUtils.Success(
        IfThen(LAtivo, 'Paciente reativado com sucesso', 'Paciente inativado com sucesso'), LData))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.AtualizarAtivo']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.Excluir(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LInativado: Boolean;
  LExiste: TJSONObject;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      LExiste := Service.ObterPorId(LId);
      if not Assigned(LExiste) then
      begin
        Res.Send<TJSONObject>(TResponseUtils.NotFound('Paciente'))
          .Status(THTTPStatus.NotFound);
        Exit;
      end;
      LExiste.Free;

      LInativado := Service.Excluir(LId);
      TAuditoriaService.Registrar(Req, 'DELETE', 'PACIENTES', LId, 'Inativacao de paciente');

      if LInativado then
        Res.Send<TJSONObject>(TResponseUtils.Success('Paciente inativado com sucesso'))
          .Status(THTTPStatus.OK)
      else
        Res.Send<TJSONObject>(TResponseUtils.Success('Paciente excluido com sucesso'))
          .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.Excluir']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarAnamneses(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Anamneses listadas com sucesso', Service.ListarAnamneses(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarAnamneses']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarConsultas(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Consultas do paciente listadas com sucesso', Service.ListarConsultas(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarConsultas']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarPrescricoes(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Prescricoes do paciente listadas com sucesso', Service.ListarPrescricoes(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarPrescricoes']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarRetornos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Retornos do paciente listados com sucesso', Service.ListarRetornos(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: EPacienteValidacao do
        Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422))
          .Status(THTTPStatus.UnprocessableEntity);
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarRetornos']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarFinanceiro(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Financeiro do paciente listado com sucesso', Service.ListarFinanceiro(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarFinanceiro']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ListarDocumentos(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCorrelationId: string;
begin
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;
      Res.Send<TJSONObject>(TResponseUtils.Success('Documentos do paciente listados com sucesso', Service.ListarDocumentos(LId)))
        .Status(THTTPStatus.OK);
    except
      on E: Exception do
      begin
        LCorrelationId := ObterCorrelationId(Req);
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ListarDocumentos']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.ObterFoto(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LCaminhoCompleto: string;
  LMimeType: string;
  LCorrelationId: string;
begin
  LCorrelationId := ObterCorrelationId(Req);
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422, LCorrelationId))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      if Service.ObterFoto(LId, LCaminhoCompleto, LMimeType) then
        Res.SendFile(LCaminhoCompleto, LMimeType)
      else
        Res.Send<TJSONObject>(TResponseUtils.NotFound('Foto do paciente nao encontrada', LCorrelationId))
          .Status(THTTPStatus.NotFound);
    except
      on E: Exception do
      begin
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.ObterFoto']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Falha ao carregar foto do paciente', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

class procedure TPacienteController.AtualizarFoto(Req: THorseRequest; Res: THorseResponse; Next: TProc);
var
  Service: TPacienteService;
  LId: Integer;
  LBody: TJSONObject;
  LFotoBase64: string;
  LFotoURL: string;
  LResposta: TJSONObject;
  LCorrelationId: string;
begin
  LCorrelationId := ObterCorrelationId(Req);
  Service := TPacienteService.Create;
  try
    try
      LId := StrToIntDef(Req.Params.Items['id'], 0);
      if LId <= 0 then
      begin
        Res.Send<TJSONObject>(TResponseUtils.Error('ID invalido', 422, LCorrelationId))
          .Status(THTTPStatus.UnprocessableEntity);
        Exit;
      end;

      LBody := TResponseUtils.BodyAsJSONObject(Req);
      if not Assigned(LBody) then
        raise EPacienteValidacao.Create('Payload invalido');

      LFotoBase64 := Trim(LBody.GetValue<string>('foto_base64', LBody.GetValue<string>('foto', '')));
      LFotoURL := Service.AtualizarFoto(LId, LFotoBase64);

      TAuditoriaService.Registrar(Req, 'UPDATE', 'PACIENTE', LId, 'Atualizacao de foto de identificacao do paciente');

      LResposta := TJSONObject.Create;
      LResposta.AddPair('foto', LFotoURL);
      Res.Send<TJSONObject>(TResponseUtils.Success('Foto do paciente atualizada com sucesso', LResposta))
        .Status(THTTPStatus.OK);
    except
      on E: EPacienteValidacao do
        Res.Send<TJSONObject>(TResponseUtils.Error(E.Message, 422, LCorrelationId))
          .Status(THTTPStatus.UnprocessableEntity);
      on E: Exception do
      begin
        TLogger.Error(Format('[%s] %s', [LCorrelationId, 'PacienteController.AtualizarFoto']), E);
        Res.Send<TJSONObject>(TResponseUtils.InternalError('Ocorreu um erro interno ao processar a solicitacao', LCorrelationId))
          .Status(THTTPStatus.InternalServerError);
      end;
    end;
  finally
    Service.Free;
  end;
end;

initialization
  Swagger
    .BasePath('v1')
    .Path('pacientes')
      .Tag('Pacientes')
      .GET('Listar pacientes', 'Retorna a lista de pacientes ativos cadastrados na clinica')
        .AddResponse(200, 'Pacientes listados com sucesso')
          .Schema(TPacienteResponse)
          .IsArray(True)
        .&End
        .AddResponse(500, 'Erro interno ao listar pacientes').&End
      .&End
      .POST('Criar paciente', 'Cadastra um novo paciente no sistema')
        .AddParamBody('Paciente', 'Dados do paciente para cadastro')
          .Required(True)
          .Schema(TPacienteRequest)
        .&End
        .AddResponse(201, 'Paciente criado com sucesso')
          .Schema(TPacienteIdResponse)
        .&End
        .AddResponse(422, 'Dados invalidos para cadastro do paciente').&End
        .AddResponse(500, 'Erro interno ao criar paciente').&End
      .&End
    .&End
    .Path('pacientes/{id}')
      .Tag('Pacientes')
      .GET('Obter paciente por ID', 'Busca um paciente especifico a partir do identificador informado')
        .AddParamPath('id', 'Identificador numerico do paciente')
          .Required(True)
        .&End
        .AddResponse(200, 'Paciente encontrado')
          .Schema(TPacienteResponse)
        .&End
        .AddResponse(404, 'Paciente nao encontrado').&End
        .AddResponse(500, 'Erro interno ao consultar paciente').&End
      .&End
      .PUT('Atualizar paciente', 'Atualiza os dados cadastrais do paciente informado')
        .AddParamPath('id', 'Identificador numerico do paciente')
          .Required(True)
        .&End
        .AddParamBody('Paciente', 'Dados do paciente para atualizacao')
          .Required(True)
          .Schema(TPacienteRequest)
        .&End
        .AddResponse(200, 'Paciente atualizado com sucesso')
          .Schema(TPacienteIdResponse)
        .&End
        .AddResponse(422, 'Dados invalidos para atualizacao').&End
        .AddResponse(500, 'Erro interno ao atualizar paciente').&End
      .&End
      .DELETE('Excluir paciente', 'Realiza a exclusao logica do paciente informado')
        .AddParamPath('id', 'Identificador numerico do paciente')
          .Required(True)
        .&End
        .AddResponse(200, 'Paciente excluido com sucesso').&End
        .AddResponse(422, 'ID invalido').&End
        .AddResponse(500, 'Erro interno ao excluir paciente').&End
      .&End
    .&End
    .Path('pacientes/{id}/ativo')
      .Tag('Pacientes')
      .PATCH('Ativar ou inativar paciente', 'Alterna o status ativo/inativo do paciente preservando o historico clinico')
        .AddParamPath('id', 'Identificador numerico do paciente')
          .Required(True)
        .&End
        .AddParamBody('Status', 'Novo status do paciente')
          .Required(True)
          .Schema(TPacienteAtivoRequest)
        .&End
        .AddResponse(200, 'Status do paciente atualizado com sucesso').&End
        .AddResponse(404, 'Paciente nao encontrado').&End
        .AddResponse(422, 'Dados invalidos').&End
        .AddResponse(500, 'Erro interno ao atualizar status do paciente').&End
      .&End
    .&End
    .Path('pacientes/{id}/retornos')
      .Tag('Pacientes')
      .GET('Listar retornos do paciente', 'Retorna os planos de retorno vinculados as consultas do paciente')
        .AddResponse(200, 'Retornos listados com sucesso').&End
        .AddResponse(422, 'ID invalido').&End
        .AddResponse(500, 'Erro interno ao listar retornos').&End
      .&End
    .&End;

end.
