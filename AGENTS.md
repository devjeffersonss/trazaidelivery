# AGENTS.md — Regras Obrigatórias para IAs no Projeto TrazAi

Este arquivo define os padrões técnicos, visuais, arquiteturais e de segurança que **toda IA** deve seguir ao editar qualquer parte do ecossistema **TrazAi** (`app/`, `app/functions/`, `admin-web/`, `landing-web/`).

---

## Agentes do projeto

Os agentes em `.codex/agents/` cobrem **UI/UX** (`ui-ux.toml`), **design** (`design.toml`), **segurança** (`seguranca.toml`) e **pagamentos** (`pagamentos.toml`). Ao editar interfaces, siga também [DESIGN.md](DESIGN.md) e as skills `ui-ux-pro-max`, `impeccable`, `web-design-guidelines` e `motion-design`. Ao revisar o checkout, confira juntos as regras de acesso, a experiência no app e os valores calculados no servidor. O responsável pela integração deve validar os resultados antes da publicação.

## 1. Identidade Visual & Dark Mode (Regra de Ouro)
- **Sistema Visual**: Obsidian (`#0F1117` → `#1B2030`) + Crimson (`#EA1D2C`) + fonte **`Plus Jakarta Sans`** (local em `app/assets/fonts/`).
- **PROIBIDO emojis na UI**: use exclusivamente `Icons.*` (Flutter) e Google Material Symbols Rounded (Web).
- **Dark Mode obrigatório**: nunca fixe `Colors.white`, `AppPalette.canvas`, `AppPalette.hairline`, `AppPalette.ink` ou `AppPalette.muted` em cards, modais, textos ou chips que mudam com o tema. Use sempre:
  - `AppPalette.canvasOf(context)`
  - `AppPalette.surfaceOf(context)`
  - `AppPalette.subtleSurfaceOf(context)`
  - `AppPalette.borderOf(context)`
  - `AppPalette.inkOf(context)` / `AppPalette.mutedOf(context)`
  - `AppPalette.selectedChipOf(context, light: ..., dark: ...)`
- **Transição Light ↔ Dark**: mantenha paridade de `TextStyle.inherit` entre `AppTheme.lightTheme` e `AppTheme.darkTheme` (evite definir `titleTextStyle`/`subtitleTextStyle` em `listTileTheme` apenas em um dos temas).
- **Imagens & Firebase Storage**: sempre envie via `AppServices.images.pickImageAsDataUrl(..., storageScope: StorageUploadScope.*)` (que faz upload automático para `saborja-delivery-582.firebasestorage.app` conforme `app/storage.rules`, com fallback Base64 limitado por `maxChars` se offline) e renderize dentro de containers com `clipBehavior: Clip.antiAlias` usando `AppImage`.

### Perfis do cliente e do estabelecimento
- Em `app/lib/homePage.dart`, a aba **Meu Perfil** usa `DesktopProfile` a partir de 900 px lógicos. Abaixo desse limite, usa a lista móvel. O estado da conta e as ações ficam em `HomePage`. O componente em `app/lib/widgets/desktop_profile.dart` recebe os dados e as funções de cada atalho.
- No desktop, alinhe o perfil à barra superior. Agrupe foto e contadores na faixa de identificação, com **Minha conta** e **Benefícios** lado a lado. Evite repetir o endereço e reservar altura fixa para descrições curtas. A rota ilustrada é decorativa e não consulta o GPS.
- Preserve os atalhos de foto, endereços, pedidos, favoritos, configurações, suporte, cupons, Plus e indicação. Os contadores devem corresponder às listas que abrem, inclusive quando vazias. O cartão Plus respeita `PlatformConfig.plusEnabled`.
- Em **Perfil & Fiscal** (`app/lib/restaurant_shell_page.dart`), mantenha o contraste dos títulos e subtítulos sobre os cartões de configurações e repasses ao alternar o tema. No celular, o último item deve ficar acessível acima da barra inferior.

## 2. Internacionalização (`PT-BR`, `PT-PT`, `EN`) & Regionalização (`BR` / `PT`)
- Todo texto novo visível ao usuário deve ser cadastrado em `app/lib/services/i18n_service.dart` nas 3 variantes: **`pt-BR`**, **`pt-PT`** e **`en`**.
- Mantenha os textos padrão de `pt-BR` compatíveis com os finders dos testes existentes em `app/test/widget_test.dart`.
- Nunca fixe `'R$'` ou `'€'` na interface: use sempre `AppServices.region.formatPrice(value)`.
- Respeite as regras específicas de **Brasil (`BR`)** (`PIX`, `CNPJ`, `CPF`, `CEP`, `CNH`, `Placa`, `LGPD`) e **Portugal (`PT`)** (`MB WAY`, `Multibanco`, `IBAN`, `NIF`, `Código Postal`, `Carta de Condução`, `Matrícula`, `RGPD`).

## 3. Regras de Negócio & Landing Page
- **Landing Page (`landing-web/`)**:
  - **NUNCA** mencionar tecnologias/stack interna (Flutter, Firebase, OSRM, Leaflet, etc.) nos textos voltados ao público.
  - **NUNCA** incluir links ou acessos para o **Painel Gestor (`admin-web`)**.
  - **NUNCA** expor percentuais de comissão (`10%`, etc.) ou valores de taxas na página inicial.
- **Disponibilidade das lojas**
  - O catálogo filtra por aprovação e país ativo. Use `RestaurantModel.effectiveIsOpen()` no painel e no cliente. O campo `isOpen` sozinho não considera a agenda.
  - `StoreClock` usa o fuso das coordenadas da loja. Sem coordenadas válidas, usa Brasília (BR) ou Lisboa (PT). `StoreHoursBuilder` atualiza a tela na mudança de minuto e ao voltar ao app. Preserve turnos que atravessam a meia-noite.
  - Fora do expediente, **Abrir agora** ativa o modo manual após confirmação. **Seguir horários** retira a pausa e mantém a agenda ativa. Preserve `weeklySchedule` nos dois casos e informe falhas de gravação.
- **Precificação & Split**:
  - Frete é calculado automaticamente por km real (`RoutingService` + `DeliveryPricingService`); lojas nunca editam frete manualmente.
  - Taxas por ponta (cliente, estabelecimento, motoboy) devem ler sempre `PlatformConfig` (`percent`, `fixed`, `percent_plus_fixed`, `free`).
  - Gorjeta do motoboy tem **0%** de comissão da plataforma.
  - Benefícios do **TrazAi Plus** (frete grátis / taxa zero) não podem descontar do ganho líquido do motoboy.
- **Pedidos & Chat**:
  - Código de entrega de 4 dígitos é obrigatório para o motoboy finalizar a entrega.
  - Chat da loja fecha automaticamente quando o pedido é finalizado (`entregue`, `cancelado`, `recusado`).
  - Chat com motoboy usa `channel: 'motoboy'`, fica ativo apenas em `status == 'a_caminho'` e deve consultar Firestore com `.where('channel', isEqualTo: 'motoboy')`.

## 4. Segurança Firestore & Backend
- O checkout usa `app/functions/src/payments/stripeCheckout.ts` para pedidos digitais e em dinheiro. Preserve a criação no servidor, a idempotência e a validação de moeda, valor e sessão. Em dinheiro, use `pendente_entrega` até a confirmação da entrega.
- O servidor revalida o cashback na transação de criação. Apenas o servidor e administradores autorizados podem conceder saldo e benefícios Plus. A ativação de novas assinaturas aguarda integração de cobrança.
- Mantenha `stripe_checkouts` privado. A gravação do pedido e o uso do cupom ocorrem na mesma transação após a confirmação do Stripe. O cancelamento de um pedido pago inicia o reembolso e exige confirmação do provedor para marcar `reembolsado`.
- Use `app/functions/test_rules.mjs` com o emulador Firestore após compilar as funções. As credenciais do checkout ficam no Secret Manager e os testes locais usam `.secret.local` com chaves de teste.
- Qualquer campo novo gravado no Firestore **exige** atualização correspondente em `app/firestore.rules`, validação com o emulador (`test_rules.mjs`) e deploy das regras.
- Proteja campos privilegiados (`accountType`, `approvalStatus`, `documentsStatus`, auditorias e totais financeiros) contra edição indevida por clientes/parceiros.
- Mantenha a lógica financeira de `app/functions/src/config.ts`, `app/lib/services/pricing_service.dart` e `admin-web/management.js` sempre sincronizada.

## 5. Checklist Obrigatório Antes de Entregar
Sempre execute e confirme **0 erros** antes de responder ao usuário:
1. `Set-Location app; flutter analyze`
2. `Set-Location app; flutter test` *(atualize `_FakeFirestoreService` em `app/test/widget_test.dart` sempre que alterar `FirestoreService`)*
3. `Set-Location app; flutter build web --no-wasm-dry-run` *(quando alterar o app Flutter)*
4. `node --check admin-web/app.js; node --check admin-web/management.js` *(quando alterar o Admin Web)*
5. `Set-Location app/functions; npm run build; npm test` *(quando alterar Cloud Functions)*
6. Em Windows PowerShell 5.1, nunca use `&&` ou `||` — use `;` e verifique `$LASTEXITCODE`.

Ao alterar os perfis, confira a troca de tema, os atalhos e a rolagem em largura móvel e desktop. Os testes de regressão ficam em `app/test/widget_test.dart`. Para horários e fusos, consulte também `app/test/store_hours_test.dart`.
