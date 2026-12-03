/// The plant that lives in the smart pot.
class Plant {
  const Plant({
    required this.id,
    required this.name,
    required this.species,
    required this.family,
    required this.commonName,
  });

  final String id;

  /// Display name. Shown as-is in every language.
  final String name;

  /// Botanical name, rendered in italics.
  final String species;
  final String family;
  final String commonName;
}

const myPlant = Plant(
  id: 'pot-1',
  name: 'Succulent plant',
  species: 'Haworthiopsis limifolia',
  family: 'Asphodelaceae',
  commonName: 'Fairy Washboard',
);
