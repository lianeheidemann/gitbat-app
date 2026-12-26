import 'package:flutter/foundation.dart';

/// Ignora avisos depois do [dispose]: um carregamento que termina com a tela
/// já fechada não tem mais a quem avisar, e sem isto viraria um erro.
mixin DisposeGuard on ChangeNotifier {
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
