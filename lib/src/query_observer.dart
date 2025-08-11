/// Options for observing queries in real-time.
class ObserveOptions {
  /// Whether to emit the initial state immediately.
  final bool emitInitialValue;
  
  /// Debounce time in milliseconds to batch rapid changes.
  final int? debounce;
  
  const ObserveOptions({
    this.emitInitialValue = true,
    this.debounce,
  });
}

/// Interface for controlling query observation.
abstract class QueryObserver {
  /// Stop observing the query.
  void cancel();
  
  /// Whether the observer is currently active.
  bool get isActive;
}