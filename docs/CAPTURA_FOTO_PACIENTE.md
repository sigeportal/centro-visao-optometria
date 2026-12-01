# Especificação Técnica — Captura de Foto do Paciente (Câmera Local e QR Code Mobile)

> **Status:** Planejado (documentação de referência para implementação futura)  
> **Escopo:** Evolução do módulo de Pacientes (`frontend-centro-visao` + `clinica-optometria-api`) para permitir captura de foto em tempo real pelo próprio aparelho e via leitura de QR Code em dispositivo móvel.

---

## 1. Visão Geral e Motivação

Atualmente, o sistema permite anexar uma foto do paciente apenas por upload de arquivo nos fluxos de cadastro e edição:
- [NovoPacienteModal.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/NovoPacienteModal.jsx)
- [DadosPessoaisTab.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/components/DadosPessoaisTab.jsx)
- Compressão/recorte 1:1 para WebP/JPEG via [imageCompressor.js](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/utils/imageCompressor.js)
- Persistência e validação de bytes reais no backend via [Storage.Service.pas](file:///f:/Projetos/centro-visao-optometria/clinica-optometria-api/services/Storage.Service.pas) e [Paciente.Service.pas](file:///f:/Projetos/centro-visao-optometria/clinica-optometria-api/services/Paciente.Service.pas)

Em muitas recepções de clínica, o computador do balcão **não possui webcam** ou é mais rápido fotografar o paciente usando o celular do atendente. Para atender a esses cenários, esta especificação define duas capacidades complementares:

1. **Captura pela câmera do próprio aparelho:** detecta câmeras disponíveis no dispositivo em uso (webcam USB/integrada ou câmera de tablet/celular) e permite tirar a foto diretamente na interface.
2. **Captura remota via QR Code (Celular → Computador):** gera um QR Code temporário na tela do computador; ao lê-lo com um celular, abre-se uma página enxuta que utiliza a câmera do telefone e envia a foto automaticamente para o formulário aberto no computador.

---

## 2. Feature 1 — Captura pela Câmera do Próprio Aparelho

### 2.1 Comportamento Esperado
- Antes de exibir o botão **"Tirar Foto com Câmera"**, verificar de forma silenciosa se há dispositivo de vídeo disponível (`navigator.mediaDevices?.enumerateDevices()` filtrando `kind === 'videoinput'`).
  - Observação: em alguns navegadores, os rótulos das câmeras ficam ocultos antes da primeira permissão, mas a existência de ao menos um item `videoinput` já indica presença de câmera.
- Ao clicar em **"Tirar Foto com Câmera"**, abrir um modal dedicado (renderizado via `createPortal(..., document.body)`) contendo:
  - Elemento `<video autoPlay playsInline muted>` exibindo a imagem em tempo real (com guia visual centralizada em proporção `1:1` para facilitar o enquadramento do rosto);
  - Seletor de câmera caso haja mais de uma (`deviceId`);
  - Botão **"Capturar Foto"**;
  - Pré-visualização da foto capturada com opções **"Tirar Novamente"** e **"Usar Esta Foto"**.
- Ao confirmar **"Usar Esta Foto"**:
  - Desenhar o frame em um `<canvas>` temporário, converter para `Blob`/`DataURL` e passar pelo mesmo utilitário `compressImage(...)` de [imageCompressor.js](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/utils/imageCompressor.js) (400×400 px, WebP com fallback JPEG).
  - Preencher `form.photo` (no `NovoPacienteModal`) ou `formData.photo` (no `DadosPessoaisTab`), mantendo o comportamento atual de só persistir definitivamente quando o usuário salvar o paciente.

### 2.2 Cuidados Técnicos e Limitações do Navegador
- **Contexto Seguro obrigatório (HTTPS):** APIs como `navigator.mediaDevices.getUserMedia` só funcionam em `https://` ou `http://localhost` / `http://127.0.0.1`. Em acessos via IP na rede local sem HTTPS (ex.: `http://192.168.x.x:5173`), o navegador bloqueia o acesso direto à câmera.
- **Liberação obrigatória do hardware:** ao fechar o modal, cancelar ou capturar, interromper todas as trilhas do `MediaStream` (`stream.getTracks().forEach(t => t.stop())`) para apagar o LED da webcam imediatamente e evitar vazamento de memória.
- **Tratamento de erro claro:** mapear erros como `NotAllowedError` (permissão negada), `NotFoundError` (câmera desconectada) e `NotReadableError` (câmera em uso por outro aplicativo).
- **Fallback opcional em mobile:** quando o próprio usuário estiver navegando pelo celular/tablet e `getUserMedia` não estiver disponível, oferecer `<input type="file" accept="image/*" capture="user" />`.

---

## 3. Feature 2 — Captura Remota via QR Code (Celular → Computador)

### 3.1 Fluxo Ponta a Ponta

```text
[PC - Atendente logado (JWT)]          [API Delphi/Horse + Firebird]          [Celular - Página Pública]
             |                                       |                                    |
  1. Clica "Capturar via Celular"                    |                                    |
  -------- POST /v1/capturas-foto -----------------> |                                    |
             |   (gera token 256-bit, TTL 5 min,     |                                    |
             |    salva hash na tabela)              |                                    |
  <------- { sessao_id, token, expira_em } ----------|                                    |
             |                                       |                                    |
  2. Exibe QR Code com URL:                          |                                    |
     https://app.../captura-foto/<token>             |                                    |
             |                                       |      3. Lê QR Code e abre página   |
             |                                       | <---- GET /v1/captura-foto/<token> |
             |                                       | ----> { valida: true, expira_em }  |
             |                                       |                                    |
  4. Polling (a cada ~1,5s - 2s) com JWT             |      5. Tira foto + comprime WebP  |
  -------- GET /v1/capturas-foto/:id --------------> | <--- POST /v1/captura-foto/<token> |
             |                                       |      (valida bytes, salva temp,    |
             |                                       |       marca token como usado)      |
             |                                       | ----> 200 OK ("Foto enviada!")     |
  <------- { status: "recebida", foto_base64 } ------|                                    |
             |                                       |                                    |
  6. Preenche preview no modal/prontuário e          |                                    |
     fecha QR Code; apaga foto temporária do banco   |                                    |
```

### 3.2 Por que usar Sessão Temporária e NÃO salvar direto no Paciente?
- No **cadastro de novo paciente**, o registro ainda não existe no Firebird (`PAC_ID` não foi gerado) e o atendente pode desistir do cadastro.
- Na **edição do prontuário**, o fluxo atual exige clicar em **"Salvar Alterações"** para confirmar mudanças cadastrais.
- Portanto, a sessão de captura deve funcionar como uma **caixa de entrada temporária** devolvendo a imagem otimizada ao formulário do computador.

### 3.3 Por que persistir a Sessão no Firebird (e NÃO apenas em memória RAM)?
- Em produção (ex.: Google Cloud Run), a API pode rodar em múltiplas instâncias ou reiniciar containers entre requisições.
- Uma sessão guardada apenas em memória RAM do processo Delphi falharia se o `POST` do celular caísse em uma instância diferente da instância onde o computador faz o polling.
- Persistindo no **Firebird** (tabela dedicada com TTL curto e limpeza automática), o fluxo funciona de forma idêntica tanto localmente quanto em nuvem escalável.

---

## 4. Segurança e Privacidade (Seção Crítica)

> [!CAUTION]
> **O endpoint acionado pelo celular é uma porta de entrada externa sem autenticação JWT de usuário.** Qualquer falha de desenho aqui pode abrir brechas de upload arbitrário, acesso indevido a dados de pacientes (LGPD), enumeração de sessões ou abuso de recursos (DoS). Todas as regras abaixo devem ser tratadas como **obrigatórias**.

### 4.1 Geração, Armazenamento e Ciclo de Vida do Token
1. **Entropia criptográfica:** gerar o token no backend com gerador criptograficamente seguro (`CSPRNG`, mínimo de **256 bits / 32 bytes** codificados em hex ou Base64URL). Nunca usar IDs sequenciais (`CFS_ID`), timestamps ou `GUID` previsível.
2. **Armazenar apenas o hash do token no banco:**
   - A API retorna o `token` em texto puro **uma única vez** no momento da criação (`POST /v1/capturas-foto`), para montagem do QR Code no frontend.
   - No Firebird, gravar apenas `CFS_TOKEN_HASH` (`SHA-256` do token) e consultar sempre pelo hash em comparação exata. Assim, mesmo um vazamento de leitura da tabela não expõe tokens ativos.
3. **Expiração curta (TTL):** validade máxima sugerida de **3 a 5 minutos** (`CFS_EXPIRA_EM`). Sessões expiradas devem ser rejeitadas imediatamente no backend (não confiar no relógio do cliente).
4. **Uso único estrito (`consumido` / `recebida`):**
   - Assim que o celular concluir o envio da foto (`POST /v1/captura-foto/:token`), alterar o status para `recebida` (invalidando novos envios naquele token).
   - Assim que o computador buscar e confirmar a foto (ou cancelar/fechar o modal via `DELETE /v1/capturas-foto/:id`), remover o blob temporário e marcar a sessão como `consumida` / `cancelada`.
5. **Limpeza automática de resíduos:** ao criar novas sessões (ou em rotina periódica), apagar registros expirados/consumidos para não acumular dados temporários no banco.

### 4.2 Isolamento de Dados e Conformidade com LGPD
1. **Zero dados do paciente no endpoint público:**
   - A URL do QR Code (`/captura-foto/<token>`) e a resposta de validação (`GET /v1/captura-foto/:token`) **jamais devem conter** nome do paciente, CPF, telefone, `PAC_ID` ou qualquer informação clínica.
   - A tela do celular deve exibir apenas texto neutro, como *"Captura de foto para cadastro na clínica"* e o tempo restante de validade.
2. **Privacidade no tráfego e histórico:**
   - Em produção, exigir **HTTPS** ponta a ponta (Firebase Hosting + Cloud Run) para que o token da URL trafegue criptografado.
   - Retornar `Cache-Control: no-store` em todas as rotas de captura temporária.
   - Usar `<meta name="referrer" content="no-referrer">` na página de captura mobile para impedir que o token vaze via cabeçalho `Referer`.

### 4.3 Controle de Acesso no `Auth.Middleware.pas` e Ownership
1. **Separação explícita das rotas:**
   - **Rotas protegidas por JWT + permissão `PERM_PACIENTE_ALTERAR`:**
     - `POST /v1/capturas-foto` — cria sessão de captura (vinculada a `CFS_CRIADO_POR = UsuarioIdAutenticado(Req)`).
     - `GET /v1/capturas-foto/:id` — polling do computador para verificar status e obter a imagem recebida. **Obrigatório validar que `CFS_CRIADO_POR = UsuarioIdAutenticado(Req)`** (evita IDOR entre operadores diferentes).
     - `DELETE /v1/capturas-foto/:id` — cancela a sessão ao fechar o modal no computador (também validando `CFS_CRIADO_POR`).
   - **Rotas públicas (autenticadas exclusivamente pelo `<token>` do QR Code):**
     - `GET /v1/captura-foto/:token` — apenas valida se o token existe, está `aguardando` e não expirou.
     - `POST /v1/captura-foto/:token` — recebe a imagem enviada pelo celular.
2. **Atenção ao [Auth.Middleware.pas](file:///f:/Projetos/centro-visao-optometria/clinica-optometria-api/middlewares/Auth.Middleware.pas):**
   - Liberar na lista pública **somente** o prefixo `/v1/captura-foto/` (singular, que exige o `<token>` de 64+ chars), mantendo `/v1/capturas-foto` (plural, criação e polling que entrega a imagem) **100% protegido por JWT**.
   - **Nunca** deixar o polling que devolve a foto em rota pública.

### 4.4 Validação Estrita do Arquivo Enviado pelo Celular
Reaproveitar e reforçar a camada de segurança de [Storage.Service.pas](file:///f:/Projetos/centro-visao-optometria/clinica-optometria-api/services/Storage.Service.pas):
1. **Tamanho máximo rigoroso:** como a foto é comprimida no celular para ~30–80 KB (400×400 WebP/JPEG), limitar o payload da rota pública a no máximo **1 MB ou 2 MB** (rejeitando corpos maiores antes da decodificação completa).
2. **Validação por Magic Bytes (`DetectarTipoPorBytes`):** aceitar exclusivamente `tasJPEG`, `tasPNG` e `tasWEBP`. Nunca confiar apenas na extensão do arquivo ou no `Content-Type` enviado pelo cliente.
3. **Sem escrita direta em disco por nome do cliente:** manter a imagem temporária validada apenas no registro da sessão (ou com nome aleatório via `GerarNomeArquivoSeguro` se optar por disco) — nunca usar nomes fornecidos pelo cliente (prevenção contra Path Traversal).
4. **Rejeitar conteúdo não-imagem / scripts:** garantir que o retorno ao frontend do PC seja sempre um Data URL seguro (`data:image/webp;base64,...`, `data:image/jpeg;base64,...` ou `data:image/png;base64,...`) derivado de bytes validados.

### 4.5 Proteção contra Abuso, Brute-Force e DoS
1. **Rate limiting / bloqueio por excesso de tentativas:** limitar tentativas inválidas por IP e por sessão na rota pública `/v1/captura-foto/:token`.
2. **Limite de sessões ativas por usuário:** impedir que um operador autenticado crie dezenas de sessões simultâneas (ex.: ao abrir novo QR Code, cancelar automaticamente sessões anteriores abertas pelo mesmo usuário ou limitar a 3 sessões ativas).
3. **CORS configurado corretamente:** como a página mobile estará hospedada no mesmo domínio do frontend oficial (Firebase Hosting em produção), manter `CORS_ALLOWED_ORIGINS` restrito às origens autorizadas — **nunca usar `*`**.
4. **Trilha de Auditoria (`TAuditoriaService`):** registrar:
   - Criação da sessão de captura (`USUARIO_ID`, `CORRELATION_ID`);
   - Recebimento da foto pelo endpoint público (`IP` do celular, timestamp, tamanho e formato validado);
   - Cancelamento ou expiração.

---

## 5. Modelo de Dados e Contrato Sugerido

### 5.1 Tabela Firebird (`CAPTURA_FOTO_SESSAO`) via PortalORM
Criar `Model/UnitCapturaFotoSessao.Model.pas` seguindo o padrão `TTabelaBase` + `[TCampo]`:

| Coluna | Tipo SQL | Descrição |
|---|---|---|
| `CFS_ID` | `INTEGER NOT NULL PRIMARY KEY` | Identificador interno (usado apenas nas rotas autenticadas do PC) |
| `CFS_TOKEN_HASH` | `VARCHAR(64) NOT NULL` | SHA-256 em hex do token secreto do QR Code |
| `CFS_STATUS` | `VARCHAR(20) NOT NULL` | `aguardando`, `recebida`, `consumida`, `cancelada`, `expirada` |
| `CFS_CRIADO_POR` | `INTEGER NOT NULL` | `USU_CODIGO` do usuário que gerou o QR Code |
| `CFS_MIME_TYPE` | `VARCHAR(30)` | `image/webp`, `image/jpeg` ou `image/png` |
| `CFS_FOTO_BASE64` | `BLOB SUB_TYPE TEXT` | Conteúdo Data URL validado temporariamente (limpo após consumo) |
| `CFS_IP_ENVIO` | `VARCHAR(64)` | IP de origem do envio mobile para auditoria |
| `CFS_CRIADO_EM` | `TIMESTAMP NOT NULL` | Data/hora de criação (UTC/horário da clínica) |
| `CFS_EXPIRA_EM` | `TIMESTAMP NOT NULL` | Data/hora limite (criação + 5 minutos) |
| `CFS_RECEBIDA_EM` | `TIMESTAMP` | Data/hora em que o celular enviou a foto |

### 5.2 Resumo dos Endpoints

| Método | Rota | Auth | Finalidade |
|---|---|---|---|
| `POST` | `/v1/capturas-foto` | JWT (`PERM_PACIENTE_ALTERAR`) | Cria sessão temporária e retorna `{ id, token, expira_em }` |
| `GET` | `/v1/capturas-foto/:id` | JWT (`PERM_PACIENTE_ALTERAR` + owner) | Polling do PC; quando `status === 'recebida'`, retorna `foto` e marca como `consumida` (limpando o blob) |
| `DELETE` | `/v1/capturas-foto/:id` | JWT (`PERM_PACIENTE_ALTERAR` + owner) | Cancela e limpa a sessão ao fechar o modal no PC |
| `GET` | `/v1/captura-foto/:token` | Pública (token 256-bit) | Valida se o QR Code ainda está ativo antes de abrir a câmera no celular |
| `POST` | `/v1/captura-foto/:token` | Pública (token 256-bit) | Recebe e valida a foto capturada no celular |

---

## 6. Experiência do Usuário (UX) Sugerida

### 6.1 No Computador ([NovoPacienteModal.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/NovoPacienteModal.jsx) e [DadosPessoaisTab.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/components/DadosPessoaisTab.jsx))
Substituir o botão único por ações claras na área da foto:
- **Enviar arquivo** (fluxo atual via seletor de arquivos);
- **Usar câmera deste aparelho** (exibido quando houver `videoinput` detectado);
- **Capturar pelo celular (QR Code)** (abre modal com QR Code, contador regressivo de expiração, botão *"Gerar novo QR Code"* caso expire e feedback automático *"Foto recebida!"*).

### 6.2 No Celular (Rota pública `/captura-foto/:token`)
- Página fora do layout administrativo (sem sidebar/menu, sem tokens no `localStorage`).
- **Passo 1:** valida `GET /v1/captura-foto/:token`. Se inválido/expirado/já utilizado, exibe mensagem clara pedindo para gerar um novo QR Code no computador.
- **Passo 2:** botão grande para abrir a câmera (priorizando `getUserMedia` com `facingMode: 'environment'` e botão para alternar frontal/traseira; fallback para `<input type="file" accept="image/*" capture="environment" />` caso o navegador bloqueie `getUserMedia` em HTTP local).
- **Passo 3:** pré-visualização da foto cortada/comprimida com `compressImage(...)` + botão **"Confirmar e Enviar para o Computador"**.
- **Passo 4:** tela de conclusão *"Foto enviada com sucesso! Você já pode fechar esta aba."*

---

## 7. Roteiro de Implementação Recomendado (Ordem Segura)

1. **Fase 1 — Câmera local (Frontend):**
   - Criar componente reutilizável `CameraCaptureModal.jsx` (via `createPortal`) + hook de detecção de câmera (`enumerateDevices`).
   - Integrar em [NovoPacienteModal.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/NovoPacienteModal.jsx) e [DadosPessoaisTab.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/components/Pacientes/components/DadosPessoaisTab.jsx).
2. **Fase 2 — Sessão segura de captura no Backend (Delphi/Horse):**
   - Criar `UnitCapturaFotoSessao.Model.pas`, `CapturaFoto.Service.pas` e `CapturaFoto.Controller.pas`.
   - Implementar geração de token CSPRNG + hash SHA-256, TTL, uso único, validação de ownership (`CFS_CRIADO_POR`), rate limit, validação de magic bytes e auditoria.
   - Registrar somente `/v1/captura-foto/` na exceção de rota pública do [Auth.Middleware.pas](file:///f:/Projetos/centro-visao-optometria/clinica-optometria-api/middlewares/Auth.Middleware.pas).
3. **Fase 3 — QR Code no Desktop + Página Mobile (Frontend):**
   - Instalar biblioteca leve de geração de QR Code (ex.: `qrcode.react` ou `qrcode`).
   - Criar modal `QrCodeFotoModal.jsx` com polling + cancelamento automático no `unmount`/fechamento.
   - Criar página pública `/captura-foto/:token` no [App.jsx](file:///f:/Projetos/centro-visao-optometria/frontend-centro-visao/src/App.jsx) e integrá-la aos fluxos de foto.
4. **Fase 4 — Testes de Segurança e Fluxo:**
   - Testar token expirado, reutilização de token já usado, tentativa de polling por outro usuário (IDOR), upload de arquivo não-imagem disfarçado (magic bytes inválidos), payload acima do limite e cancelamento no PC.
