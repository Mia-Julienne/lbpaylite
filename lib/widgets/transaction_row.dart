import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../core/tokens.dart';

enum TransactionDirection { incoming, outgoing }

class TransactionRowData {
  const TransactionRowData({
    required this.counterparty,
    required this.occurredAt,
    required this.amountXaf,
    required this.direction,
    this.network,
  });

  final String counterparty;
  final DateTime occurredAt;
  final int amountXaf;
  final TransactionDirection direction;
  final String? network;
}

class TransactionRow extends StatelessWidget {
  const TransactionRow({required this.tx, super.key});

  final TransactionRowData tx;

  @override
  Widget build(BuildContext context) {
    final isIncoming = tx.direction == TransactionDirection.incoming;
    final time = formatWhen(tx.occurredAt);
    final amount = formatSigned(
      isIncoming ? tx.amountXaf.abs() : -tx.amountXaf.abs(),
    );

    return Semantics(
      label:
          '${tx.counterparty}, $time${tx.network == null ? '' : ', ${_networkName(tx.network!)}'}, $amount',
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: AppTokens.charcoal50,
            borderRadius: BorderRadius.circular(AppTokens.transactionRadius),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.transactionHorizontalPadding,
            vertical: AppTokens.transactionVerticalPadding,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppTokens.transactionInnerVerticalPadding,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tx.counterparty,
                        style: AppTokens.action.copyWith(color: AppTokens.text),
                      ),
                      SizedBox(height: AppTokens.gap2),
                      Text(
                        tx.network == null
                            ? time
                            : '$time · ${_networkName(tx.network!)}',
                        style: AppTokens.t12.copyWith(
                          color: AppTokens.slate600,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: AppTokens.gap12),
                Text(
                  amount,
                  textAlign: TextAlign.end,
                  style: (isIncoming ? AppTokens.t16medium : AppTokens.action)
                      .copyWith(
                        color: isIncoming
                            ? AppTokens.emerald800
                            : AppTokens.formError,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _networkName(String network) => switch (network.toLowerCase()) {
  'mtn' => 'MTN MoMo',
  'orange' => 'Orange Money',
  'wallet' => 'LBPay wallet',
  _ => network,
};
