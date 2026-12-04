unit App.Routes;

interface

type
  TAppRoutes = class
  public
    class procedure Routes;
    class procedure Registrar;
  end;

implementation

uses
  Horse,
  Horse.GBSwagger,
  Paciente.Controller,
  AgendaDisponibilidade.Controller,
  Agenda.Controller,
  Consulta.Controller,
  FichaClinica.Controller,
  Dashboard.Controller,
  Autorizacao.Controller,
  Funcionario.Controller,
  Catalogo.Controller,
  ParceriaPortalAdmin.Controller,
  PortalParceiro.Controller,
  CapturaFoto.Controller,
  Paciente.Service,
  Agenda.Service,
  Atendimento.Service,
  Funcionario.Service,
  Parceria.Service,
  ParceriaPortalAdmin.Service,
  Procedimento.Service,
  OrigemPaciente.Service,
  Autorizacao.Service,
  FichaClinica.Service,
  FichaClinicaDados.Service,
  ConfiguracaoClinica.Service,
  ConfiguracaoClinica.Controller,
  Consulta.Service,
  CapturaFoto.Service,
  Auditoria.Service,
  Auth.Middleware, 
  Auth.Controller;

type
  {$M+}
  THealthResponse = class
  private
    Fstatus: string;
  published
    property status: string read Fstatus write Fstatus;
  end;
  {$M-}

class procedure TAppRoutes.Routes;
begin
  TAuditoriaService.Inicializar;
  TAutorizacaoService.Inicializar;
  TFuncionarioService.Inicializar;
  TParceriaPortalAdminService.Inicializar;
  TParceriaService.Inicializar;
  TProcedimentoService.Inicializar;
  TOrigemPacienteService.Inicializar;
  TFichaClinicaService.Inicializar;
  TFichaClinicaDadosService.Inicializar;
  TConfiguracaoClinicaService.Inicializar;
  TPacienteService.Inicializar;
  TCapturaFotoService.Inicializar;
  TAgendaService.Inicializar;
  TAtendimentoService.Inicializar;
  TConsultaService.Inicializar;
  THorse.Use(MiddlewareAuth);

  THorse.Get('/health',
    procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
    begin
      Res.Send('ok');
    end);

  TAuthController.Registrar;
  TAutorizacaoController.Registrar;
  TFuncionarioController.Registrar;
  TCatalogoController.Registrar;
  TParceriaPortalAdminController.Registrar;
  TPacienteController.Registrar;
  TCapturaFotoController.Registrar;
  TAgendaDisponibilidadeController.Registrar;
  TAgendaController.Registrar;
  TConsultaController.Registrar;
  TFichaClinicaController.Registrar;
  TConfiguracaoClinicaController.Registrar;
  TDashboardController.Registrar;
  TPortalParceiroController.Registrar;
end;

class procedure TAppRoutes.Registrar;
begin
  Routes;
end;

initialization
  Swagger
    .Path('health')
      .Tag('Infraestrutura')
      .GET('Health check', 'Retorna o status simples de disponibilidade da API')
        .AddResponse(200, 'API operando normalmente')
          .Schema(THealthResponse)
        .&End
      .&End
    .&End;

end.
