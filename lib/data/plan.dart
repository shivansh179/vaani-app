/// Plan entitlement matrix — the one place that decides what each plan gets.
/// The review found Free/Pro gating contradicting itself across screens;
/// every gated feature in the UI must read from here.
enum PlanFeature { whatsappSummaries, askMemory }

class Plan {
  final String name;
  final double monthlyHours;
  final String? priceLabel;
  final Set<PlanFeature> features;

  const Plan({required this.name, required this.monthlyHours, required this.features, this.priceLabel});

  bool has(PlanFeature f) => features.contains(f);

  static const free = Plan(name: 'Free', monthlyHours: 3, features: {});
  static const pro = Plan(
    name: 'Pro',
    monthlyHours: 15,
    priceLabel: '₹1,999/year incl. GST',
    features: {PlanFeature.whatsappSummaries, PlanFeature.askMemory},
  );
}

extension PlanFeatureLabel on PlanFeature {
  String get label => switch (this) {
    PlanFeature.whatsappSummaries => 'WhatsApp summaries',
    PlanFeature.askMemory => 'Ask your memory',
  };
}
