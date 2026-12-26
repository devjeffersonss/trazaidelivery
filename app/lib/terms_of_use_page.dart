import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'services/app_services.dart';
import 'services/region_service.dart';
import 'theme/app_motion.dart';

class _LegalSection {
  const _LegalSection({
    required this.number,
    required this.title,
    required this.icon,
    required this.paragraphs,
  });

  final String number;
  final String title;
  final IconData icon;
  final List<String> paragraphs;
}

/// Tela oficial de Termos de Uso e Política de Privacidade (LGPD • RGPD) do TrazAi.
class TermsOfUsePage extends StatefulWidget {
  const TermsOfUsePage({
    super.key,
    this.initialTab = 0,
    this.showAcceptAction = false,
  });

  /// 0 = Termos de Uso | 1 = Privacidade (LGPD / RGPD)
  final int initialTab;
  final bool showAcceptAction;

  @override
  State<TermsOfUsePage> createState() => _TermsOfUsePageState();
}

class _TermsOfUsePageState extends State<TermsOfUsePage> {
  late int _selectedTab;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
  }

  static const List<_LegalSection> _termsSections = [
    _LegalSection(
      number: '1',
      title: 'Objeto e Natureza da Plataforma',
      icon: Icons.handshake_outlined,
      paragraphs: [
        'O TrazAi é uma plataforma tecnológica de intermediação digital que conecta Clientes, Estabelecimentos Parceiros (mercados, farmácias, bebidas, alimentação, pet shop, conveniência e outros) e Entregadores Parceiros independentes no Brasil e em Portugal.',
        'O TrazAi não fabrica nem vende os produtos ofertados pelas lojas e não mantém vínculo empregatício com estabelecimentos ou entregadores parceiros.',
      ],
    ),
    _LegalSection(
      number: '2',
      title: 'Cadastro, Contas Separadas e Aprovação',
      icon: Icons.verified_user_outlined,
      paragraphs: [
        'As contas são separadas por perfil (Cliente, Estabelecimento ou Entregador). É obrigatório fornecer dados verdadeiros e manter suas credenciais em sigilo.',
        'Estabelecimentos e Entregadores passam por aprovação prévia da gestão da plataforma e devem manter os dados cadastrais e fiscais sempre atualizados.',
      ],
    ),
    _LegalSection(
      number: '3',
      title: 'Documentos (KYC) e Requisitos de Entregadores',
      icon: Icons.badge_outlined,
      paragraphs: [
        'Para ficar online e receber entregas, o Entregador deve concluir a verificação documental (Brasil: CPF, CNH válida, RG, selfie e placa; Portugal: NIF, Carta de Condução válida, Cartão de Cidadão/AR, selfie e matrícula).',
        'A habilitação vencida bloqueia automaticamente a entrada em modo online até o envio e aprovação do documento renovado.',
      ],
    ),
    _LegalSection(
      number: '4',
      title: 'Frete por KM, Taxas (10% × 3), Gorjetas e Cashback',
      icon: Icons.receipt_long_rounded,
      paragraphs: [
        'O frete é calculado automaticamente pela distância real de rota pelas ruas entre a loja e o destino do cliente, considerando tarifa base, valor por km e eventual tarifa dinâmica regional.',
        'Padrão da plataforma: taxa de 10% sobre o pedido ao Cliente, comissão de 10% ao Estabelecimento (repasse líquido de 90% dos itens) e taxa de 10% sobre a corrida ao Entregador (repasse líquido de 90% do frete).',
        'Gorjetas voluntárias são repassadas 100% ao Entregador (0% de comissão da plataforma). Cupons e saldo de cashback seguem as regras e prazos exibidos no aplicativo.',
      ],
    ),
    _LegalSection(
      number: '5',
      title: 'Pagamentos e Repasses (Brasil & Portugal)',
      icon: Icons.payments_outlined,
      paragraphs: [
        'Brasil (R\$): PIX, Cartão de Crédito, Débito e Dinheiro na entrega; repasses para parceiros via Chave PIX.',
        'Portugal (€): MB WAY, Multibanco, Cartão e Dinheiro na entrega; repasses para parceiros via IBAN ou MB WAY.',
        'Em entregas avulsas (motoboy sob demanda), o estabelecimento é responsável pelos dados do destinatário e pelo conteúdo do pacote despachado.',
      ],
    ),
    _LegalSection(
      number: '6',
      title: 'Código Seguro de 4 Dígitos e Cancelamentos',
      icon: Icons.pin_outlined,
      paragraphs: [
        'Cada pedido aceito gera um código exclusivo de 4 dígitos. O cliente deve informá-lo ao entregador somente no recebimento presencial; a corrida só é finalizada após a confirmação desse código.',
        'Cancelamentos antes do aceite da loja têm reembolso integral quando pagos antecipadamente. Após o preparo ou saída para entrega, solicitações passam pela análise do SAC.',
        'É proibido ofertar ou transportar itens ilícitos, perigosos, medicamentos controlados sem autorização legal ou bebidas alcoólicas para menores de 18 anos.',
      ],
    ),
    _LegalSection(
      number: '7',
      title: 'Obrigações Fiscais dos Estabelecimentos',
      icon: Icons.account_balance_outlined,
      paragraphs: [
        'Cada estabelecimento é exclusivamente responsável pelos dados fiscais informados (CNPJ, Razão Social, Regime Tributário e IE no Brasil; NIF/NIPC, Firma e Regime de IVA em Portugal) e pela emissão do documento fiscal oficial exigido por lei.',
        'A nota/comprovante térmico emitido no app serve para conferência operacional do pedido e exibe os dados fiscais cadastrados pela loja emissora.',
      ],
    ),
    _LegalSection(
      number: '8',
      title: 'Conduta, Suspensão e Foro Aplicável',
      icon: Icons.gavel_rounded,
      paragraphs: [
        'O chat do pedido é encerrado automaticamente após a entrega. Fraudes, documentos falsos, abuso de cupons ou conduta abusiva sujeitam a conta à suspensão imediata com aviso no aplicativo.',
        'Aplica-se a legislação brasileira (CDC e LGPD) para usuários no Brasil e a legislação portuguesa/europeia (incluindo RGPD e mecanismos RAL) para usuários em Portugal.',
      ],
    ),
  ];

  static const List<_LegalSection> _privacySections = [
    _LegalSection(
      number: '1',
      title: 'Conformidade LGPD (Brasil) e RGPD (Portugal)',
      icon: Icons.shield_outlined,
      paragraphs: [
        'O tratamento de dados pessoais no TrazAi segue a Lei Geral de Proteção de Dados (Lei nº 13.709/2018 — Brasil) e o Regulamento Geral sobre a Proteção de Dados (Regulamento UE 2016/679 — Portugal).',
        'O TrazAi não vende nem comercializa dados pessoais de clientes, lojistas ou entregadores.',
      ],
    ),
    _LegalSection(
      number: '2',
      title: 'Dados Coletados e Finalidade',
      icon: Icons.folder_shared_outlined,
      paragraphs: [
        'Coletamos dados cadastrais (nome, e-mail, telefone, foto, endereços, veículo e dados de repasse), dados fiscais de estabelecimentos (CNPJ/NIF) e histórico de pedidos para viabilizar compras, entregas, suporte e repasses.',
        'Documentos de verificação KYC de entregadores (CPF/NIF, CNH/Carta, RG/CC, CRLV e selfie) ficam armazenados em área privada acessível apenas ao próprio titular e à equipe de auditoria autorizada.',
      ],
    ),
    _LegalSection(
      number: '3',
      title: 'Uso de Localização (GPS)',
      icon: Icons.my_location_rounded,
      paragraphs: [
        'A localização GPS é usada para identificar automaticamente o país (Brasil ou Portugal), facilitar o preenchimento de endereços, calcular a rota real de entrega, distribuir corridas por proximidade e permitir o rastreamento ao vivo do pedido em rota.',
      ],
    ),
    _LegalSection(
      number: '4',
      title: 'Seus Direitos como Titular',
      icon: Icons.manage_accounts_outlined,
      paragraphs: [
        'A qualquer momento você pode solicitar acesso, correção, portabilidade, revogação de consentimento ou eliminação dos seus dados pessoais (observados prazos legais fiscais e antifraude) diretamente pelo menu Ajuda e SAC do aplicativo.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final region = AppServices.region.current;
    final sections = _selectedTab == 0 ? _termsSections : _privacySections;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.darkHeaderOverlayStyle,
      child: Scaffold(
        backgroundColor: AppPalette.canvasOf(context),
        appBar: AppBar(
          title: const Text('Termos e Privacidade'),
          backgroundColor: AppPalette.obsidian,
          foregroundColor: Colors.white,
          systemOverlayStyle: AppTheme.darkHeaderOverlayStyle,
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
              decoration: const BoxDecoration(
                color: AppPalette.obsidian,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppPalette.crimson.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.description_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TrazAi • Documentos Legais',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Versão 1.0 • Atualizado em 20/12/2026 • ${region == AppRegion.pt ? 'Portugal (RGPD)' : 'Brasil (LGPD)'}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _buildTabChip(
                            key: const Key('terms_tab_uso'),
                            label: 'Termos de Uso',
                            selected: _selectedTab == 0,
                            onTap: () => setState(() => _selectedTab = 0),
                          ),
                          const SizedBox(width: 8),
                          _buildTabChip(
                            key: const Key('terms_tab_privacidade'),
                            label: 'Privacidade (LGPD / RGPD)',
                            selected: _selectedTab == 1,
                            onTap: () => setState(() => _selectedTab = 1),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < sections.length; i++) ...[
                          _buildSectionCard(sections[i]),
                          if (i < sections.length - 1)
                            const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppPalette.surfaceOf(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppPalette.borderOf(context),
                            ),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.support_agent_rounded,
                                size: 20,
                                color: AppPalette.crimson,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Dúvidas sobre estes Termos ou sobre seus dados pessoais? Fale com nossa equipe pelo menu Ajuda e SAC dentro do aplicativo.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppPalette.muted,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (widget.showAcceptAction)
              SafeArea(
                top: false,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: BoxDecoration(
                    color: AppPalette.surfaceOf(context),
                    border: Border(
                      top: BorderSide(color: AppPalette.borderOf(context)),
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 740),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          key: const Key('terms_accept_and_return_button'),
                          onPressed: () => Navigator.of(context).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppPalette.crimson,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text(
                            'Li e concordo com os termos',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: AppMotion.quick,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? AppPalette.crimson
              : Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppPalette.crimson
                : Colors.white.withValues(alpha: 0.16),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard(_LegalSection section) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppPalette.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppPalette.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppPalette.crimsonSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  section.icon,
                  size: 18,
                  color: AppPalette.crimson,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${section.number}. ${section.title}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < section.paragraphs.length; i++) ...[
            Text(
              section.paragraphs[i],
              style: const TextStyle(
                fontSize: 13,
                color: AppPalette.muted,
                height: 1.5,
              ),
            ),
            if (i < section.paragraphs.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
