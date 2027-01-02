# TrazAi — Ecossistema Multi-Categoria de Delivery (Brasil & Portugal)

**TrazAi** é uma plataforma completa de delivery multi-categoria (mercados, farmácias, bebidas, alimentação, pet shop, conveniência, eletrônicos e outros), construída com **Flutter (Mobile + Web)**, **Firebase (Auth, Cloud Firestore, Cloud Functions v2, Cloud Messaging)**, **Painel Gestor Web (`admin-web`)** e **Landing Page Editorial (`landing-web`)**.

O ecossistema opera nativamente no **Brasil (`BR • R$`)** e em **Portugal (`PT • €`)**, com suporte a **3 idiomas (`PT-BR`, `PT-PT` e `English`)**, **Modo Claro / Escuro (Dark Mode)**, precificação por quilometragem real pelas ruas (`OSRM` / `Mapbox`), **modalidades de ganho configuráveis pelo administrador**, clube **TrazAi Plus**, verificação de documentos (**KYC**), monitor de balcão (**KDS**) com impressão térmica `58mm/80mm` e dados fiscais (**CNPJ / NIF**) em todas as notas.

---

## 1. Identidade Visual Unificada (Light & Dark Mode)

Todo o ecossistema — **App Mobile (Android/iOS)**, **App Web (Desktop)**, **Painel Gestor (`admin-web`)** e **Landing Page (`landing-web`)** — segue o mesmo design system **Obsidian + Crimson**:

| Token | Light Mode | Dark Mode | Uso |
| :--- | :--- | :--- | :--- |
| **TrazAi Obsidian** | `#0F1117` → `#1B2030` | `#0F1117` → `#1B2030` | Cabeçalhos (Mobile e Web), docks flutuantes, cards hero, sidebar do Admin |
| **TrazAi Crimson** | `#EA1D2C` (`#C81421` hover) | `#EA1D2C` | CTAs principais, marca, rotas no mapa, badges ativos e alertas |
| **Canvas** | `#F4F5F9` | `#0B0D12` | Fundo principal das telas (`AppPalette.canvasOf(context)`) |
| **Surface** | `#FFFFFF` | `#151923` | Cards de produtos, lojas, perfil, pedidos e modais (`AppPalette.surfaceOf(context)`) |
| **Subtle Surface** | `#F7F7F9` | `#1E2433` | Campos de texto, chips não selecionados e blocos internos (`AppPalette.subtleSurfaceOf(context)`) |
| **Border / Hairline** | `#E5E7EF` | `#262C3D` | Bordas e divisores (`AppPalette.borderOf(context)`) |
| **Ink / Muted** | `#14171F` / `#646978` | `#F3F4F6` / `#9CA3AF` | Tipografia primária e secundária (`AppPalette.inkOf(context)` / `mutedOf(context)`) |
| **Chip Selecionado** | `#FFF0F1` (ou pastel) | `#431620` / `#143A26` | Chips selecionados com contraste garantido (`AppPalette.selectedChipOf(context)`) |
| **Emerald** | `#16A34A` | `#22C55E` | Status online, ganhos líquidos, cashback e validações aprovadas |
| **Tipografia** | **`Plus Jakarta Sans`** (`400–800`) | **`Plus Jakarta Sans`** (`400–800`) | Empacotada localmente em `app/assets/fonts/` (offline-first, zero FOUT) |
| **Ícones** | **Google Material Symbols / `Icons.*`** | **Google Material Symbols / `Icons.*`** | 100% vetorial — **proibido uso de emojis na UI** |
| **Superfícies** | **Liquid Glass (`liquid_glass_renderer`)** | **Liquid Glass** | Docks flutuantes e pílulas de sacola com aceleração GPU/Impeller |

---

## 2. Estrutura do Repositório

```text
projeto-flutter-aprendizado/
├── app/                          # Aplicativo principal Flutter (Android, iOS e Web)
│   ├── assets/
│   │   ├── brand/                # Logos oficiais TrazAi (horizontal, claro, vertical, ícone)
│   │   └── fonts/                # Plus Jakarta Sans (Regular, Medium, SemiBold, Bold, ExtraBold)
│   ├── functions/                # Backend Firebase Cloud Functions v2 (TypeScript / Node 22, southamerica-east1)
│   │   ├── src/
│   │   │   ├── config.ts         # Motor financeiro espelhado (modalidades de ganho, Plus, cashback)
│   │   │   ├── payments/         # Stripe Checkout, cálculo de pedidos e confirmação de pagamentos
│   │   │   ├── triggers/         # Push FCM em novos pedidos/status e auditoria KYC/aprovação
│   │   │   └── scheduled/        # Expiração automática de pedidos sem aceite + bloqueio CNH vencida
│   │   └── test/                 # Testes unitários do backend (9/9 passando)
│   ├── lib/
│   │   ├── homePage.dart         # Experiência Cliente (Mobile + Desktop Web, Ofertas de Hoje, Plus, Indique & Ganhe)
│   │   ├── checkout_page.dart    # Checkout, agendamento, cupons, cashback, Plus, gorjeta e frete por km real
│   │   ├── order_tracking_page.dart      # Rastreio GPS + polilinha real + chat loja/motoboy + foto comprovante
│   │   ├── order_feedback_page.dart      # Avaliação pós-entrega (estrelas + checkboxes + gorjeta)
│   │   ├── order_receipt_page.dart       # Nota/Fatura do pedido + dados fiscais (CNPJ/NIF) + ESC/POS (58/80mm)
│   │   ├── app_settings_page.dart        # Aparência (Dark Mode), Idioma (PT-BR / PT-PT / EN), País/GPS e Regras
│   │   ├── terms_of_use_page.dart        # Termos de Uso e Política de Privacidade (LGPD & RGPD)
│   │   ├── fiscal_settings_page.dart     # Configurações fiscais do lojista (CNPJ BR / NIF PT)
│   │   ├── restaurant_shell_page.dart    # Shell do Estabelecimento (Monitor KDS, Lojas, Financeiro, Perfil)
│   │   ├── restaurants_portal_page.dart  # Lojas, abertura manual e retorno à agenda
│   │   ├── restaurant_orders_page.dart   # Pedidos em tempo real + Modo Monitor KDS (3 colunas) + Agendados
│   │   ├── restaurant_finance_page.dart  # Dashboard Financeiro da Loja + gráfico 7 dias + CSV
│   │   ├── restaurant_menu_page.dart     # Gestão de catálogo, estoque rápido (-/+) e disponibilidade
│   │   ├── restaurant_form_page.dart     # Cadastro da loja, horários semanais, cashback e CNPJ/NIF
│   │   ├── dish_form_page.dart           # Cadastro de produto, preço riscado, Oferta de Hoje, grupos e estoque
│   │   ├── dispatch_motoboy_page.dart    # Chamar Motoboy Avulso (vendas externas / telefone / balcão)
│   │   ├── motoboy_shell_page.dart       # Shell do Entregador (online/offline, swipe, Waze, rota combinada 2 paradas, foto comprovante, chat cliente)
│   │   ├── courier_documents_page.dart   # Envio de documentos KYC (RG/CNH/Selfie/CRLV)
│   │   ├── services/
│   │   │   ├── i18n_service.dart         # Internacionalização nativa: pt-BR, pt-PT e en
│   │   │   ├── theme_service.dart        # Controlador global Light / Dark / System
│   │   │   ├── routing_service.dart      # Roteamento real OSRM / Mapbox + cache 2 min + fallback
│   │   │   ├── pricing_service.dart      # Motor de taxas editáveis, TrazAi Plus, km dinâmico, gorjeta 100% e cashback
│   │   │   ├── region_service.dart       # Regras Brasil (BR) e Portugal (PT) + validadores CPF/CNPJ/NIF/CNH
│   │   │   ├── store_clock.dart          # Hora local do estabelecimento
│   │   │   ├── firestore_service.dart    # Integração Cloud Firestore em tempo real
│   │   │   ├── backend_api_service.dart  # Cliente HTTP para Cloud Functions v2
│   │   │   ├── location_service.dart     # GPS, geocodificação, validação de país e ajuste no mapa
│   │   │   ├── navigation_service.dart   # Abertura automática no Waze / Google Maps
│   │   │   ├── receipt_service.dart      # Cupom térmico 58/80mm, PDF, ESC/POS e dados fiscais
│   │   │   └── order_sound_service.dart  # Campainha WAV sintética para novos pedidos e alertas
│   │   ├── theme/app_motion.dart         # Light & Dark Theme, helpers AppPalette.*Of(context) e animações GPU
│   │   └── widgets/                      # Liquid Glass, AppImage, AddressPicker/Editor (apelidos + portaria), Gate
│   │       ├── desktop_profile.dart      # Perfil do cliente em duas colunas
│   │       └── store_hours_builder.dart  # Edição dos horários semanais
│   ├── firestore.rules                   # Regras de segurança em produção (111/111 testes no emulador)
│   └── test/                             # Testes unitários e de widgets do Flutter
├── admin-web/                    # Painel Administrativo "TrazAi Gestor" (HTML/CSS/JS + Firebase + Leaflet)
│   ├── index.html                # Dashboard, KYC modal, modalidades de ganho, Plus, Indique & Ganhe, mapa e SAC
│   ├── app.js                    # Dashboard, aprovações, revisão KYC com zoom/rotação, SAC e pedidos
│   ├── management.js             # Modalidades de ganho, tarifas, Plus/Indicação, cupons, repasses, mapa Mapbox, RBAC
│   └── styles.css                # Design system Obsidian + Crimson + Plus Jakarta Sans
├── landing-web/                  # Página Institucional Editorial (sem exposição de stack técnica, % ou link do Gestor)
│   ├── index.html                # Showcase editorial, 4 pilares de logística inteligente, BR/PT e links do app
│   ├── termos.html               # Termos de Uso e Política de Privacidade públicos (LGPD & RGPD)
│   ├── scene3d.js                # Mochila térmica 3D interativa (Three.js ESM)
│   ├── app.js                    # Animações GSAP e alternância Brasil/Portugal
│   └── styles.css                # Layout editorial alinhado à identidade TrazAi
├── TERMOS_DE_USO.md              # Documento jurídico base (LGPD Brasil + RGPD Portugal)
├── AGENTS.md                     # Regras obrigatórias de engenharia e UI para IAs que trabalharem neste repositório
└── README.md                     # Esta documentação
```

---

## 3. Funcionalidades Implementadas Até Aqui

### A. Aplicativo do Cliente (`Mobile + Web Desktop`)
- **Tela inicial**. A busca e as categorias precedem a lista de lojas. No celular, os filtros rolam horizontalmente e **Ver tudo** expande a lista. No desktop, as lojas ocupam uma grade de duas ou três colunas. As capas usam fotos do catálogo e as lojas de demonstração usam imagens ilustrativas locais. [Claro](docs/inicio-claro.png) · [Escuro](docs/inicio-escuro.png) · [Desktop](docs/inicio-desktop.png)
- **Idiomas (`PT-BR`, `PT-PT`, `EN`) & Modo Escuro (Dark Mode)**: alternância instantânea em *Configurações do Aplicativo*, persistida no perfil do usuário.
- **Autenticação completa**: Login, Cadastro (com campo opcional de código de indicação `TRAZ-XXXX` e aceite dos Termos de Uso), Recuperação de senha, **Google Sign-In** e **Apple Sign-In**.
- **Detecção automática de país (`BR` / `PT`)**: identifica o país pelo GPS, aplica moeda (`R$` ou `€`) e meios de pagamento locais (`PIX` no Brasil; `MB WAY / Multibanco` em Portugal).
- **Endereços com Apelidos e Instruções Fixas**: apelidos (`Casa`, `Trabalho`, `Outro`) com ícones próprios e instruções de portaria/interfone preenchidas automaticamente no checkout.
- **Promoções com Preço Riscado & Ofertas de Hoje**: selos `-XX% OFF`, preço anterior riscado nos cards/detalhes/catálogo e carrossel dedicado **Ofertas de Hoje** na Home.
- **Catálogo multi-categoria & Filtros rápidos**: 9 categorias, filtros combináveis (*Aberto agora*, *Nota 4.5+*, *Até 30 min*, *Com cashback*), ordenação e grupos de adicionais obrigatórios/opcionais.
- **Clube `TrazAi Plus`**: benefícios para assinaturas ativas, com frete grátis até o raio configurado e isenção de taxa de serviço. Novas ativações aguardam integração com a cobrança de assinaturas.
- **Indique & Ganhe (`TRAZ-XXXX`)**: código exclusivo no Perfil do Cliente e do Entregador com cópia, compartilhamento via WhatsApp e saldo utilizável no checkout.
- **Agendamento de Entrega**: escolha entre *Entregar agora* ou *Agendar entrega* (Hoje/Amanhã + janelas de horário), visível no rastreio, no painel do lojista e na nota térmica.
- **Rastreio ao Vivo, Chat Exclusivo com Motoboy & Foto Comprovante**:
  - Polilinha real das ruas (`OSRM` / `Mapbox`), ETA ao vivo e código seguro de 4 dígitos.
  - Canal de chat isolado `motoboy` (com respostas rápidas) ativo somente durante `status == 'a_caminho'`; chat com loja encerrado após entrega.
  - Exibição da foto comprovante de entrega anexada pelo entregador.
- **Avaliação pós-entrega + SAC + Termos de Uso**: estrelas separadas (loja e motoboy), checkboxes de qualidade, gorjeta 100% para o entregador e central de suporte.

#### Meu Perfil

A partir de 900 px lógicos, a foto, o nome e os contadores ficam na mesma faixa. O desenho da rota é decorativo e não consulta o GPS. Em telas menores, o perfil usa uma lista de uma coluna.

- **Minha conta** reúne endereços, pedidos, favoritos, região, configurações e suporte. A região mostra os meios de pagamento do país ativo.
- **Favoritos, Endereços e Cupons** são atalhos clicáveis. Favoritos mostra as lojas salvas no país selecionado. Se a lista estiver vazia, o atalho leva ao catálogo.
- **Benefícios** permite aplicar `PRIMEIRA20` à sacola, consultar o TrazAi Plus quando habilitado e copiar ou compartilhar o código de indicação. Outros cupons disponíveis podem ser selecionados no pagamento.

Prévias com dados de demonstração em [tema escuro, 1440 px](docs/perfil-cliente-escuro.png) e [tema claro, 1024 px](docs/perfil-cliente-claro.png).

[HomePage](app/lib/homePage.dart) controla os dados e as ações. [DesktopProfile](app/lib/widgets/desktop_profile.dart) organiza a tela. O [teste de regressão](app/test/widget_test.dart) verifica o alinhamento das colunas, os atalhos e a aplicação do cupom.

#### Checkout Stripe

Os agentes de [segurança](.codex/agents/seguranca.toml), [design](.codex/agents/design.toml) e [pagamentos](.codex/agents/pagamentos.toml) revisam o projeto seguindo [AGENTS.md](AGENTS.md).

O cliente escolhe Pix ou cartão em BRL no Brasil e MB WAY, Multibanco ou cartão em EUR em Portugal (todos validados na conta Stripe TrazAi delivery), pagando **diretamente dentro do aplicativo TrazAi** (via `PaymentIntent` + Stripe Payment Element embutido no app Web via `HtmlElementView` e no Android/iOS via `WebView` + `stripeElement`, sem redirecionar para o Checkout Pro externo). A opção em dinheiro continua no fluxo de pagamento na entrega. Caso precise desativar o Multibanco em uma compilação específica, passe `--dart-define=STRIPE_MULTIBANCO_ENABLED=false`.

O servidor consulta o catálogo (incluindo grupos de adicionais/opções com preços autoritativos) e a rota (Mapbox Directions, com fallback para OSRM e estimativa Haversine), calcula o preço e compara o total com o valor apresentado pelo app. A tentativa fica em `stripe_checkouts`, acessível apenas pelo servidor. O app aguarda a rota real antes de enviar o total, guarda o identificador local da tentativa para retomar ou cancelar o pagamento e informa o motivo caso um meio de pagamento ainda não esteja habilitado na conta Stripe. A loja recebe o pedido digital após a confirmação do Stripe. Para dinheiro, o servidor cria o pedido com pagamento pendente na entrega. A transação revalida o cashback e registra o uso do cupom uma única vez.

Para publicar, o projeto Firebase precisa do plano Blaze. Configure `STRIPE_SECRET_KEY` e `STRIPE_CHECKOUT_WEBHOOK_SECRET` no Secret Manager. No emulador, use apenas credenciais de teste em `app/functions/.secret.local`. O endpoint de produção é `https://southamerica-east1-saborja-delivery-582.cloudfunctions.net/stripeCheckoutWebhook`. Inscreva-o em `payment_intent.succeeded`, `payment_intent.payment_failed`, `payment_intent.canceled`, `checkout.session.completed`, `checkout.session.async_payment_succeeded`, `checkout.session.async_payment_failed`, `checkout.session.expired`, `refund.created` e `refund.updated`.

Valide as funções de checkout e o webhook antes de publicar as regras e o app. As versões antigas do app tentam gravar pagamentos digitais diretamente e precisam ser atualizadas. O teste com o emulador Firestore usa `app/functions/test_rules.mjs` após compilar o backend. [Fluxo de pagamento](app/functions/src/payments/stripeCheckout.ts) · [Cálculo do pedido](app/functions/src/payments/checkoutQuote.ts)

### B. Aplicativo do Estabelecimento (`Mobile + Monitor Web KDS`)
- **Perfil & Fiscal** usa as cores do tema nos cartões de configurações e repasses. No celular, a lista permite rolar até o último item acima da barra de navegação.
- **Modo Monitor de Balcão (KDS Web/Desktop)** em 3 colunas com alerta sonoro WAV, badge de pedidos agendados e auto-impressão térmica ao aceitar.
- **Nota / Fatura com Dados Fiscais**: CNPJ/NIF, Razão Social/Firma, IE/CAE, Regime e endereço presentes na visualização, cupom `58mm`/`80mm`, ESC/POS, PDF e envio por chat.
- **Gestão completa de loja e catálogo**: preços promocionais (`originalPrice` + `isFlashDeal`), grupos obrigatórios/opcionais, controle de estoque rápido (`-`/`+`), horário semanal automático, cashback configurável (`0%–15%`) e **Motoboy Avulso**.
- **Disponibilidade da loja**. O catálogo mostra estabelecimentos aprovados do país selecionado pelo cliente. A agenda segue a hora local da loja, inclusive nos turnos que passam da meia-noite. Sem coordenadas válidas, o app usa o horário de Brasília para BR e de Lisboa para PT.
- Em **Lojas**, toque no interruptor fora do horário para escolher **Abrir agora** ou **Seguir horários**. A primeira opção ativa o modo manual até uma pausa ou a reativação da agenda em **Editar → Horários automáticos por dia**. A segunda remove a pausa e respeita os horários cadastrados. As duas opções preservam a grade semanal.
- **Dashboard Financeiro da Loja**: KPIs, gráfico de 7 dias, Top 5 itens e exportação CSV.

### C. Aplicativo do Motoboy / Estafeta
- **Verificação KYC (`BR` e `PT`)** + bloqueio automático de CNH/Carta vencida.
- **Rota Combinada (até 2 entregas simultâneas)**: aceita 2ª parada próxima (`<= 4,5 km`), exibe banner de paradas ordenadas e transmite GPS simultaneamente para todas as entregas ativas.
- **Chat direto com o cliente** em rota + **Foto comprovante de entrega** opcional junto ao código de 4 dígitos.
- **Operação de Corridas**: Online/Offline, fila inteligente por proximidade, aceite por arraste (swipe), navegação automática Waze/Google Maps, meta diária e Indique & Ganhe.

### D. Painel Administrativo Web (`TrazAi Gestor`) & Backend (`Cloud Functions v2`)
- **Modalidades de Ganho Editáveis por Ponta**: para **Cliente**, **Estabelecimento** e **Motoboy**, o admin pode escolher em tempo real entre `percent` (`%`), `fixed` (valor fixo), `percent_plus_fixed` (híbrido) ou `free` (isento), além de configurar **TrazAi Plus** e **Indique & Ganhe**.
- **Gestão Operacional Completa**: aprovações, revisão KYC com lightbox, mapa operacional ao vivo com rotas Mapbox e fallback OSRM, cupons, banners, repasses PIX/IBAN, avaliações/feedback, SAC, comunicados broadcast, RBAC e CSV.
- **Cloud Functions v2 (`app/functions/`)**: push FCM automático em criação/atualização de pedidos, expiração automática de pedidos sem aceite, guarda de CNH vencida e endpoints HTTP preparados para pagamento/webhook/confirmação server-side.

---

## 4. Regras Obrigatórias para Novas IAs e Contribuidores

> **IMPORTANTE:** Qualquer agente de IA (Antigravity, Cursor, Claude Code, Codex, Copilot, etc.) ou desenvolvedor que modificar este projeto **DEVE** seguir rigorosamente as regras abaixo (também registradas em [AGENTS.md](AGENTS.md)):

### 4.1 Identidade Visual, Dark Mode e Ícones
1. **ZERO emojis na interface**: use exclusivamente **Flutter `Icons.*`** (no app) e **Google Material Symbols Rounded** (no `admin-web` e `landing-web`). Nunca insira emojis Unicode (`🍔`, `🛵`, `✅`, etc.) em textos ou botões da UI.
2. **Dark Mode obrigatório em todo novo widget ou tela**:
   - **Nunca** use `Colors.white`, `AppPalette.canvas`, `AppPalette.hairline`, `AppPalette.ink` ou `AppPalette.muted` diretamente em superfícies/textos que alternam entre claro e escuro.
   - Use **sempre** os helpers dinâmicos de [app_motion.dart](app/lib/theme/app_motion.dart):
     - Fundo da tela: `AppPalette.canvasOf(context)`
     - Cards e modais: `AppPalette.surfaceOf(context)`
     - Inputs e blocos internos: `AppPalette.subtleSurfaceOf(context)`
     - Bordas e divisores: `AppPalette.borderOf(context)`
     - Textos: `AppPalette.inkOf(context)` e `AppPalette.mutedOf(context)`
     - `ChoiceChip` / `FilterChip` selecionados: `AppPalette.selectedChipOf(context, light: ..., dark: ...)`
   - **Nunca** coloque `titleTextStyle`/`subtitleTextStyle` apenas no `darkTheme` sem paridade no `lightTheme` (causa falha de interpolação `TextStyle.lerp` ao trocar de tema).
3. **Tipografia única**: use sempre `Plus Jakarta Sans` (já empacotada em `app/assets/fonts/`).
4. **Otimização de imagens**: toda imagem selecionada pelo usuário deve passar por `AppServices.images.pickImageAsDataUrl(...)` com redimensionamento, compressão e limite de caracteres (`maxChars`), e nunca ultrapassar os limites do card (`clipBehavior: Clip.antiAlias` + `AppImage`).

### 4.2 Internacionalização (`PT-BR`, `PT-PT` e `EN`) e Regras Regionais (`BR` / `PT`)
5. **Três idiomas obrigatórios**: qualquer nova string visível ao usuário deve ser adicionada em [i18n_service.dart](app/lib/services/i18n_service.dart) nas três tabelas (`AppLanguage.ptBr`, `AppLanguage.ptPt` e `AppLanguage.en`).
6. **Preservar compatibilidade de testes em `pt-BR`**: `AppLanguage.ptBr` é o idioma padrão nos testes — nunca altere textos existentes usados como finders em `app/test/widget_test.dart` sem revisar os testes.
7. **Suporte duplo Brasil (`BR • R$`) e Portugal (`PT • €`)**:
   - Sempre formate valores via `AppServices.region.formatPrice(value)` (nunca escreva `'R\$'` fixo na UI).
   - Respeite diferenças regionais: Brasil (`PIX`, `CNPJ`, `CPF`, `CEP`, `CNH`, `Placa Mercosul`, `LGPD`) vs Portugal (`MB WAY`, `Multibanco`, `IBAN`, `NIF/Contribuinte`, `Código Postal`, `Carta de Condução`, `Matrícula PT`, `RGPD`).

### 4.3 Regras de Negócio e Privacidade Pública
8. **Landing Page (`landing-web/`)**:
   - **Nunca** exponha stack técnica/tecnologias usadas (Flutter, Firebase, OSRM, etc.) no texto público da landing page.
   - **Nunca** adicione links, botões ou referências de acesso ao **Painel Gestor (`admin-web`)** na landing page.
   - **Nunca** exiba percentuais de comissão (`10%`, etc.), valores fixos ou simuladores de taxas na landing page (mantenha o foco nos benefícios operacionais).
9. **Regras financeiras e logística**:
   - O estabelecimento **nunca** define manualmente o valor da entrega; o frete é calculado por km real via `DeliveryPricingService` + `RoutingService`.
   - As taxas de cliente, estabelecimento e motoboy devem sempre respeitar as modalidades editáveis em `PlatformConfig` (`percent`, `fixed`, `percent_plus_fixed`, `free`), e **gorjetas são 100% do entregador** (0% de comissão da plataforma).
   - O **TrazAi Plus** zera frete (dentro do raio) e/ou taxa de serviço do cliente **sem reduzir o repasse líquido do entregador**.
   - **Chat da loja** encerra quando o pedido termina (`entregue`, `cancelado`, `recusado`); **Chat do motoboy** (`channel == 'motoboy'`) só existe enquanto `status == 'a_caminho'` e deve consultar Firestore com `.where('channel', isEqualTo: 'motoboy')`.
   - **Código de entrega de 4 dígitos** é obrigatório para o motoboy finalizar a corrida.

### 4.4 Segurança (`firestore.rules`), Backend e Validação Obrigatória
10. **Sincronia entre código e `app/firestore.rules`**:
    - Sempre que criar ou alterar campos gravados no Firestore (`users`, `orders`, `dishes`, `restaurants`, `platform_config`, `messages`, etc.), **atualize `app/firestore.rules`**, rode os testes no **Firebase Emulator** (`test_rules.mjs`) e faça deploy das regras.
    - Nunca permita que clientes ou parceiros alterem campos privilegiados (`accountType`, `approvalStatus`, `documentsStatus`, `platformTotalRevenue`, etc.).
11. **Não quebrar o build ou os testes**:
    - Antes de concluir qualquer alteração, rode obrigatoriamente:
      - `flutter analyze` (deve retornar **0 issues**)
      - `flutter test` (todos os testes devem passar — ao adicionar métodos em `FirestoreService`, atualize `_FakeFirestoreService` em `app/test/widget_test.dart`)
      - `flutter build web --no-wasm-dry-run` (quando alterar o app Flutter)
      - `node --check admin-web/app.js` / `node --check admin-web/management.js` (quando alterar o Admin Web)
      - Execute `npm run build` em `app/functions` e, se a compilação passar, execute `npm test` ao alterar Cloud Functions.
12. **Ambiente Windows PowerShell 5.1**: em comandos de terminal neste workspace, não use `&&` nem `||`; encadeie com `;` e cheque `$LASTEXITCODE`.

---

## 5. Segurança & Cobertura de Testes Atual

| Camada | Comando | Última verificação registrada |
| :--- | :--- | :--- |
| **Flutter Analyze** | `cd app; flutter analyze` | **0 alertas / 0 erros** |
| **Flutter Unit & Widget Tests** | `cd app; flutter test` | **48 / 48 passando** |
| **Flutter Web** | `cd app; flutter build web --no-wasm-dry-run` | **Compilação concluída** |
| **Cloud Functions v2 Tests** | `cd app/functions; npm test` | **16 / 16 passando** |
| **Firestore Rules Emulator** | `firebase emulators:exec --project demo-trazai --only firestore "node functions/test_rules.mjs"` | Autorização, cobrança, reembolso e concorrência validados |
| **Admin Web Syntax Check** | `node --check admin-web/app.js; node --check admin-web/management.js` | **0 erros** |

---

## 6. Como Rodar Localmente

### Pré-requisitos
- **Flutter SDK** `3.50+` (Dart `3.14+`)
- **Node.js** `20+` / `22`
- **Firebase CLI** (`npx firebase-tools`)

### 1. Instalar dependências e testar o App Flutter
```powershell
cd app
flutter pub get
flutter analyze
flutter test
```

### 2. Rodar no Emulador / Celular (Android ou iOS)
```powershell
cd app
flutter run
```

### 3. Compilar e servir o App Flutter Web (`http://localhost:5174`)
```powershell
cd app
flutter build web --no-wasm-dry-run
npx http-server build/web -p 5174 -c-1
```

### 4. Servir o Painel Admin Web (`http://localhost:5173`) e Landing Page (`http://localhost:5175`)
```powershell
npx http-server admin-web -p 5173 -c-1
npx http-server landing-web -p 5175 -c-1
```

### 5. Compilar e testar o Backend (`app/functions`)
```powershell
cd app/functions
npm install
npm run build
npm test
```

---

## 7. Roadmap de Futuras Mudanças

### Fase 1 — Pagamentos Reais e Produção Backend
- [x] Publicar o Stripe Checkout e o webhook de produção da conta TrazAi delivery. Validar a criação de sessões para Pix e cartão em BRL e MB WAY, Multibanco e cartão em EUR.
- [ ] Validar uma cobrança real de ponta a ponta (pagamento liquidado no banco) e acompanhar o repasse.
- [ ] Configurar repasses automáticos para estabelecimentos e entregadores.
- [ ] **Hardening Server-Side**: mover ativação de `TrazAi Plus` e crédito de bônus `Indique & Ganhe` exclusivamente para Cloud Functions autenticadas via webhook de pagamento.

### Fase 2 — Infraestrutura e Escala
- [ ] **Firebase Storage / Cloudflare R2**: migrar fotos de catálogo, logos, comprovantes de entrega e KYC de Data URLs no Firestore para Storage com URLs assinadas e conversão automática WebP.
- [ ] **GPS em Background Nativo**: serviço em foreground no Android (`FOREGROUND_SERVICE_LOCATION`) e background location no iOS para envio contínuo de localização enquanto o entregador navega no Waze.
- [x] **Mapbox** no app, no Gestor e no cálculo de frete. Defina `MAPBOX_ACCESS_TOKEN` em `app/.env.local` e use `--dart-define-from-file=.env.local` ao executar ou compilar o Flutter a partir de `app/`. No Gestor, crie `admin-web/mapbox.local.js` com `window.TRAZAI_MAPBOX_TOKEN = 'SEU_TOKEN_PUBLICO';`. O backend usa `MAPBOX_ACCESS_TOKEN` em `app/functions/.env`. Use apenas tokens públicos `pk.` no cliente e um token separado para o servidor se houver restrições por domínio.
- [ ] **Roteamento de contingência**: configurar `OSRM_BASE_URL` no app e nas funções para usar uma instância própria.

### Fase 3 — Fiscal, Compliance e Publicação
- [ ] **Emissão Fiscal Automatizada**: NFC-e / NFS-e (Brasil) e faturação certificada AT / SAF-T (Portugal).
- [ ] **Verificação KYC com OCR / Prova de Vida**: validação automática de CNH/NIF e comparação facial com selfie.
- [ ] **Deploy em Domínio Próprio e Lojas**: Firebase Hosting / Cloudflare Pages + publicação `.aab` (Google Play) e `.ipa` (App Store) com CI/CD no GitHub Actions.
