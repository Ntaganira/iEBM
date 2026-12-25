class InvoiceSaveOutcome {
  const InvoiceSaveOutcome({required this.fileName, this.path});

  final String fileName;
  final String? path;

  bool get hasLocalPath => path != null && path!.isNotEmpty;
}
