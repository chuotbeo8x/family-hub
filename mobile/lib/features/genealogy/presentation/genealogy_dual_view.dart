import 'package:flutter/material.dart';
import '../widgets/patrilineal_tree_widget.dart';
import '../widgets/ego_network_graph_widget.dart';

enum GenealogyViewMode {
  patrilineal, // Cây Phụ Hệ Dòng Họ
  egoCentric,  // Mạng Lưới Họ Hàng 360°
}

class GenealogyDualView extends StatefulWidget {
  const GenealogyDualView({super.key});

  @override
  State<GenealogyDualView> createState() => _GenealogyDualViewState();
}

class _GenealogyDualViewState extends State<GenealogyDualView> {
  GenealogyViewMode _mode = GenealogyViewMode.patrilineal;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: SegmentedButton<GenealogyViewMode>(
            segments: const [
              ButtonSegment<GenealogyViewMode>(
                value: GenealogyViewMode.patrilineal,
                label: Text('Cây Phụ Hệ'),
                icon: Icon(Icons.account_tree),
              ),
              ButtonSegment<GenealogyViewMode>(
                value: GenealogyViewMode.egoCentric,
                label: Text('Mạng Lưới 360°'),
                icon: Icon(Icons.hub),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (Set<GenealogyViewMode> newSelection) {
              setState(() {
                _mode = newSelection.first;
              });
            },
          ),
        ),
        Expanded(
          child: InteractiveViewer(
            boundaryMargin: const EdgeInsets.all(40),
            minScale: 0.5,
            maxScale: 2.5,
            child: Center(
              child: _mode == GenealogyViewMode.patrilineal
                  ? const PatrilinealTreeWidget()
                  : const EgoNetworkGraphWidget(),
            ),
          ),
        ),
      ],
    );
  }
}
