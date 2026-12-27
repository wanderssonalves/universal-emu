class CoreItem {
  final String id;
  final String name;
  final String system;
  final List<String> extensions;
  final bool requiresBios;
  final String version;

  const CoreItem({
    required this.id,
    required this.name,
    required this.system,
    required this.extensions,
    required this.requiresBios,
    this.version = 'v1.0.0',
  });
}
