# DESIGN.md — Sistema de Design & Craft UI/UX do TrazAi

Documento de referência visual e de experiência do usuário para todo o ecossistema **TrazAi** (`app/` Flutter Mobile + Web, `admin-web/` Painel Gestor e `landing-web/` Página Institucional), conduzido pelo agente especialista `.codex/agents/ui-ux.toml` com base em `AGENTS.md`, `ui-ux-pro-max`, `impeccable`, `web-design-guidelines` e `motion-design`.

---

## 1. Direção Estética & Personalidade
- **Modo de superfície**:
  - **App Cliente / Loja / Motoboy / Admin (`Operate`)**: precisão, leitura imediata, densidade equilibrada, zero ruído visual e ações claras em 1 toque.
  - **Landing Page (`Persuade`)**: impacto editorial, narrativa visual limpa, foco em benefícios reais (zero jargão de stack técnica ou percentuais de taxa).
- **Assinatura de Marca**: **Obsidian + Crimson** com tipografia geométrica **`Plus Jakarta Sans`**.

---

## 2. Tokens de Cor (Light & Dark Mode)

| Papel Semântico | Light Mode | Dark Mode | Helper Flutter (`AppPalette`) |
| :--- | :--- | :--- | :--- |
| **Brand Primary** | `#EA1D2C` | `#EA1D2C` (`#FF6873` em texto sobre escuro) | `AppPalette.crimson` |
| **Obsidian Header** | `#0F1117` → `#1B2030` | `#0F1117` → `#1B2030` | `AppPalette.obsidian` |
| **Canvas (Fundo)** | `#F4F5F9` | `#0B0D12` | `AppPalette.canvasOf(context)` |
| **Surface (Cards/Modais)** | `#FFFFFF` | `#151923` | `AppPalette.surfaceOf(context)` |
| **Subtle Surface (Inputs/Chips)** | `#F7F7F9` | `#1E2433` | `AppPalette.subtleSurfaceOf(context)` |
| **Border / Divider** | `#E5E7EF` | `#262C3D` | `AppPalette.borderOf(context)` |
| **Ink (Texto Primário)** | `#14171F` | `#F3F4F6` | `AppPalette.inkOf(context)` |
| **Muted (Texto Secundário)** | `#646978` | `#9CA3AF` | `AppPalette.mutedOf(context)` |
| **Selected Chip / Tint** | `#FFF0F1` (ou pastel) | `#431620` / `#143A26` / `#2B2112` | `AppPalette.selectedChipOf(context, ...)` |
| **Success (Emerald)** | `#16A34A` | `#4ADE80` | `AppPalette.emerald` |
| **Warning (Amber)** | `#D97706` | `#FBBF24` | Âmbar semântico |

**Regra de contraste (`ui-ux-pro-max` + `impeccable`)**:
- Texto normal ≥ `4.5:1`; títulos grandes e bordas de controle ≥ `3:1` em **ambos os temas**.
- Nunca usar `Colors.white`, `Colors.black`, `Colors.grey.shade*`, `AppPalette.ink`, `AppPalette.muted` ou `AppPalette.hairline` diretamente em cards, modais, badges ou textos dinâmicos.
- **Exceção controlada**: palco fotográfico de produtos packshot com fundo branco (`BoxFit.contain`, margem `6 px`) mantém fundo branco limpo para não criar faixas escuras ao redor de garrafas/embalagens.

---

## 3. Tipografia & Escala (`Plus Jakarta Sans`)
- **Display / Hero**: `24–28 px`, peso `800–900`, tracking `-0.5` a `-0.6`, `height: 1.12`.
- **Título de Seção**: `19–22 px`, peso `800`, tracking `-0.3` a `-0.4`.
- **Título de Card**: `14.5–15.5 px`, peso `800`.
- **Corpo / Label**: `13–14 px`, peso `500–600`, `height: 1.45`.
- **Metadado / Badge**: `11–12 px`, peso `600–700` (nunca texto corrido < `12 px`).
- **Preços e contadores**: sempre formatados via `AppServices.region.formatPrice(valor)` e com peso `800`.

---

## 4. Espaçamento, Breakpoints & Elevação
- **Ritmo de grade**: múltiplos de `4 px` / `8 px` (`8 / 12 / 14 / 16 / 20 / 24`).
- **Breakpoints oficiais**:
  - `< 600 px`: Celular (navegação inferior Liquid Glass, colunas simples, safe areas).
  - `600–899 px`: Tablet / celular largo.
  - `900–1039 px`: Desktop compacto (TopBar unificada + grade 2 colunas).
  - `>= 1040 px`: Desktop amplo. A tela inicial limita a largura a `1360 px`, com margens internas de `28 px` e grade de até três lojas por linha. Pedidos usa duas colunas.
- **Elevação única (`impeccable`)**: prefira `1 px` de borda semântica (`AppPalette.borderOf(context)`) com sombra sutil opcional apenas em cards principais; evite borda forte + sombra pesada + cards aninhados sem função.
- **Raios de borda**: cards `16–20 px`, botões/inputs `12–14 px`, badges/chips `8–20 px`.
- **Alvos de toque**: mínimo `44×44` (iOS/Web) e `48×48` (Android).

---

## 5. Sistema Ótico Liquid Glass (Global: Flutter + Web)
- **Motor Flutter (`app/lib/widgets/liquid_glass_ui.dart`)**:
  - `AppLiquidGlass`: refração física GPU (`liquid_glass_renderer`) + superelipse contínua + brilho especular duplo para barras flutuantes (`AppLiquidGlassNavBar`), cartões hero e painéis de destaque.
  - `AppLiquidGlassSurface`: superfície Liquid Glass otimizada para `60 fps` em listas, grades, perfis e formulários, combinando preenchimento translúcido adaptativo Light/Dark, borda especular dupla diagonal (`_SpecularGlassRimPainter`) e `BackdropFilter` opcional para modais, barras fixas e cartões de autenticação.
  - `AppLiquidGlassAppBar`, `AppLiquidGlassPill` e `AppLiquidGlassSheet`: cabeçalhos, selos sobre fotos e folhas inferiores em vidro fosco Obsidian/adaptativo.
- **Motor Web (`admin-web/styles.css` e `landing-web/styles.css`)**:
  - Tokens `--lg-blur: blur(22px) saturate(185%)`, `--lg-rim-light` e `--lg-rim-dark` (realces especulares internos no topo-esquerdo e reflexo suave inferior) aliados a filtro SVG ótico progressivo, preservando contraste WCAG ≥ `4.5:1`.

---

## 6. Ícones & Motion (`motion-design`)
- **Zero emojis**: apenas `Icons.*` (Flutter) e Google Material Symbols Rounded (Web), com peso consistente.
- **Personalidade de movimento**: **Snappy Corporate / Premium** (decisivo, sem exagero):
  - Micro-feedback / press (`MotionPressScale`): `120–160 ms`, `ease-out`.
  - Entrada de cards (`MotionEntrance` / `MotionStagger`): `220–320 ms`, stagger `<= 40 ms`, orçamento total `< 450 ms`.
  - Transições de tema e estado (`AnimatedContainer`): `180–220 ms`.
  - Respeitar sempre `MediaQuery.disableAnimationsOf(context)` / `prefers-reduced-motion`.

---

## 7. Componentes compartilhados

O agente `design` mantém os componentes de base nas três interfaces. O agente `ui-ux` orienta a composição das telas.

| Componente | Flutter | Gestor e landing page |
| --- | --- | --- |
| Ação primária | `AppPalette.crimsonDark` | `--action` |
| Texto de destaque | `AppPalette.crimsonTextOf(context)` | `--accent-text` |
| Botão e campo | Raio de 12 px | `--control-radius` |
| Cartão | Raio de 18 px | `--radius` |

| Palco de produto | `ProductShowcaseStage` / `ProductFallbackStage` | `--surface` / `--lg-surface-well` |

Use #C81421 para ações com texto branco e #B9121E para texto de destaque em superfícies claras. Sobre Obsidian, use #FF6873. Mantenha #EA1D2C na marca e nos elementos gráficos. O Painel Gestor (`admin-web/`) suporta alternância completa Light / Dark (`[data-theme="dark"]`, persistida em `trazai_admin_theme`), alinhada aos mesmos tokens Obsidian do App Flutter.

## 8. Checklist Pré-Entrega UI/UX
1. Testar visualmente em **Light Mode** e **Dark Mode** (zero texto escuro sobre escuro ou caixa branca estourando no escuro).
2. Testar em **Celular (`375–390 px`)** e **Desktop Web (`1040–1440 px`)** sem overflow nem espaços vazios artificiais.
3. Confirmar **0 emojis**, textos traduzidos em **PT-BR / PT-PT / EN** e moeda dinâmica (`R$` / `€`).
4. Confirmar informações filtradas por papel (**Cliente** não vê regras fiscais/repasse/placa de parceiros; **Landing** não expõe stack/taxas/Admin).
5. Executar `flutter analyze`, `flutter test`, `flutter build web --no-wasm-dry-run` e `node --check` nos JS com **0 erros**.
