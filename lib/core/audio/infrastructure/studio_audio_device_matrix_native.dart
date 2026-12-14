part of 'studio_audio_device_matrix_service.dart';

extension StudioAudioMatrixNativeIntegration on StudioAudioDeviceMatrixService {
  void _initDspChain() {
    final chain = StudioMasterDspChainFactory.create(_matrix);
    _filterLow = chain.low;
    _filterMid = chain.mid;
    _filterHigh = chain.high;
    _dynamicsProcessor = chain.dynamics;
    _syncNativeMasterDsp();
  }

  void _syncNativeMasterDsp() {
    AudioMatrixNativeControlSynchronizer.syncMasterDsp(
      _nativeAudioEngine,
      _matrix,
    );
  }

  void _reconfigureNativeEngine() {
    AudioMatrixNativeControlSynchronizer.reconfigure(
      _nativeAudioEngine,
      _matrix,
    );
  }
}
