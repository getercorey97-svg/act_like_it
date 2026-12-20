/**
 * ACT LIKE IT™ — MediaPipe Face Landmarker WASM + Real Web Audio RMS Bridge
 * (Computer & iOS Safari PWA)
 *
 * Provides 100% on-device ($0 cloud cost) FACS Action Unit telemetry,
 * 5-second Neutral Face Baseline sampling, and real Web Audio API microphone
 * RMS dBFS metering across Chrome, Edge, Firefox, Safari, and iOS PWA.
 * Zero face-mesh debug lines are drawn during live takes; fails gracefully if offline.
 */
(function () {
  'use strict';

  var VISION_BUNDLE_URL =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/vision_bundle.mjs';
  var VISION_WASM_ROOT =
    'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@0.10.18/wasm';
  var FACE_MODEL_URL =
    'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task';

  var landmarker = null;
  var initPromise = null;
  var initFailed = false;
  var lastAnalyzeMs = 0;
  var MIN_INTERVAL_MS = 180; // ~5.5 FPS scientific telemetry throttle
  var scratchCanvas = null;
  var scratchCtx = null;

  // Real-world Web Audio API microphone RMS dBFS monitor
  var audioCtx = null;
  var micAnalyser = null;
  var micSourceNode = null;
  var micTimeData = null;
  var ownedMicStream = null;
  var micStarting = false;

  function clamp(v, lo, hi) {
    if (typeof v !== 'number' || !isFinite(v)) return lo;
    return v < lo ? lo : v > hi ? hi : v;
  }

  function findActiveCameraVideo() {
    var videos = document.querySelectorAll('video');
    var best = null;
    for (var i = 0; i < videos.length; i++) {
      var v = videos[i];
      if (!v) continue;
      if (!v.hasAttribute('playsinline')) v.setAttribute('playsinline', '');
      if (!v.hasAttribute('webkit-playsinline')) {
        v.setAttribute('webkit-playsinline', '');
      }
      if (v.readyState >= 2 && v.videoWidth >= 160 && v.videoHeight >= 120) {
        best = v;
        if (v.srcObject) return v;
      }
    }
    return best;
  }

  function attachStreamToAnalyser(stream) {
    if (!stream || typeof stream.getAudioTracks !== 'function') return false;
    var tracks = stream.getAudioTracks();
    if (!tracks || tracks.length === 0) return false;
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return false;
    if (!audioCtx) {
      audioCtx = new Ctx();
    }
    if (audioCtx.state === 'suspended') {
      audioCtx.resume().catch(function () {});
    }
    if (micSourceNode) {
      try {
        micSourceNode.disconnect();
      } catch (_e) {}
      micSourceNode = null;
    }
    micAnalyser = audioCtx.createAnalyser();
    micAnalyser.fftSize = 1024;
    micAnalyser.smoothingTimeConstant = 0.25;
    micTimeData = new Float32Array(micAnalyser.fftSize);
    micSourceNode = audioCtx.createMediaStreamSource(stream);
    micSourceNode.connect(micAnalyser);
    return true;
  }

  async function startMicMonitor() {
    if (micAnalyser) {
      if (audioCtx && audioCtx.state === 'suspended') {
        audioCtx.resume().catch(function () {});
      }
      return true;
    }
    if (micStarting) return false;
    micStarting = true;
    try {
      // 1. Prefer tapping an already-open camera/WebRTC MediaStream audio track (zero extra permission prompt)
      var videos = document.querySelectorAll('video');
      for (var i = 0; i < videos.length; i++) {
        var stream = videos[i] && videos[i].srcObject;
        if (stream && attachStreamToAnalyser(stream)) {
          return true;
        }
      }
      // 2. Fallback: request audio-only MediaStream for Voice-Only Radio Drama or solo takes
      if (
        navigator &&
        navigator.mediaDevices &&
        typeof navigator.mediaDevices.getUserMedia === 'function'
      ) {
        ownedMicStream = await navigator.mediaDevices.getUserMedia({
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: false,
          },
          video: false,
        });
        return attachStreamToAnalyser(ownedMicStream);
      }
      return false;
    } catch (_err) {
      return false;
    } finally {
      micStarting = false;
    }
  }

  function readLiveAudioDb() {
    if (!micAnalyser || !micTimeData) return null;
    try {
      if (audioCtx && audioCtx.state === 'suspended') {
        audioCtx.resume().catch(function () {});
      }
      micAnalyser.getFloatTimeDomainData(micTimeData);
      var sumSq = 0.0;
      for (var i = 0; i < micTimeData.length; i++) {
        var sample = micTimeData[i];
        sumSq += sample * sample;
      }
      var rms = Math.sqrt(sumSq / Math.max(1, micTimeData.length));
      if (!isFinite(rms)) return -72.0;
      var db = 20.0 * Math.log10(Math.max(rms, 1e-6));
      return Number(clamp(db, -72.0, 0.0).toFixed(2));
    } catch (_e) {
      return null;
    }
  }

  function stopMicMonitor() {
    try {
      if (micSourceNode) micSourceNode.disconnect();
    } catch (_e) {}
    micSourceNode = null;
    micAnalyser = null;
    micTimeData = null;
    if (ownedMicStream) {
      try {
        var tracks = ownedMicStream.getTracks();
        for (var i = 0; i < tracks.length; i++) {
          tracks[i].stop();
        }
      } catch (_e2) {}
      ownedMicStream = null;
    }
  }

  function blendshapeScore(categories, name) {
    if (!categories || !categories.length) return 0.0;
    for (var i = 0; i < categories.length; i++) {
      if (categories[i].categoryName === name) {
        return clamp(categories[i].score, 0.0, 1.0);
      }
    }
    return 0.0;
  }

  function extractHeadAnglesFromMatrix(matrixObj) {
    if (!matrixObj || !matrixObj.data || matrixObj.data.length < 16) {
      return { pitch: 0.0, yaw: 0.0, roll: 0.0 };
    }
    var m = matrixObj.data;
    var sy = Math.sqrt(m[0] * m[0] + m[1] * m[1]);
    var pitchRad = Math.atan2(-m[2], sy);
    var yawRad = Math.atan2(m[6], m[10]);
    var rollRad = Math.atan2(m[1], m[0]);
    var radToDeg = 180.0 / Math.PI;
    return {
      pitch: clamp(pitchRad * radToDeg, -45.0, 45.0),
      yaw: clamp(yawRad * radToDeg, -45.0, 45.0),
      roll: clamp(rollRad * radToDeg, -45.0, 45.0),
    };
  }

  function buildSampleFromResult(result, elapsedMs, frameLuma) {
    var safeLuma = Number(clamp(typeof frameLuma === 'number' ? frameLuma : 0.55, 0.0, 1.0).toFixed(3));
    if (
      !result ||
      !result.faceLandmarks ||
      result.faceLandmarks.length === 0
    ) {
      return JSON.stringify({
        elapsedMs: elapsedMs || 0,
        faceDetected: false,
        frameLuma: safeLuma,
      });
    }

    var landmarks = result.faceLandmarks[0];
    var minX = 1.0;
    var maxX = 0.0;
    var minY = 1.0;
    var maxY = 0.0;
    for (var i = 0; i < landmarks.length; i++) {
      var pt = landmarks[i];
      if (pt.x < minX) minX = pt.x;
      if (pt.x > maxX) maxX = pt.x;
      if (pt.y < minY) minY = pt.y;
      if (pt.y > maxY) maxY = pt.y;
    }

    var faceW = clamp(maxX - minX, 0.05, 1.0);
    var faceH = clamp(maxY - minY, 0.05, 1.0);
    var centerX = (minX + maxX) * 0.5;
    var centerY = (minY + maxY) * 0.5;
    var centerOffsetX = clamp((centerX - 0.5) * 2.0, -1.0, 1.0);
    var centerOffsetY = clamp((centerY - 0.5) * 2.0, -1.0, 1.0);

    var categories =
      result.faceBlendshapes &&
      result.faceBlendshapes.length > 0 &&
      result.faceBlendshapes[0].categories
        ? result.faceBlendshapes[0].categories
        : [];

    var smileL = blendshapeScore(categories, 'mouthSmileLeft');
    var smileR = blendshapeScore(categories, 'mouthSmileRight');
    var smileProb = clamp((smileL + smileR) * 0.5, 0.0, 1.0);

    var cheekSquintL = blendshapeScore(categories, 'cheekSquintLeft');
    var cheekSquintR = blendshapeScore(categories, 'cheekSquintRight');
    var duchenneCheck = clamp((cheekSquintL + cheekSquintR) * 0.5, 0.0, 1.0);

    var blinkL = blendshapeScore(categories, 'eyeBlinkLeft');
    var blinkR = blendshapeScore(categories, 'eyeBlinkRight');
    var leftEyeOpen = clamp(1.0 - blinkL, 0.0, 1.0);
    var rightEyeOpen = clamp(1.0 - blinkR, 0.0, 1.0);

    var browInnerUp = blendshapeScore(categories, 'browInnerUp');
    var browOuterUp =
      (blendshapeScore(categories, 'browOuterUpLeft') +
        blendshapeScore(categories, 'browOuterUpRight')) *
      0.5;
    var browDown =
      (blendshapeScore(categories, 'browDownLeft') +
        blendshapeScore(categories, 'browDownRight')) *
      0.5;
    var browGapRatio = clamp(
      0.32 + (browInnerUp + browOuterUp) * 0.16 - browDown * 0.14,
      0.1,
      0.65
    );
    var browTensionIndex = clamp(
      Math.max(browDown, (browInnerUp + browOuterUp) * 0.65),
      0.0,
      1.0
    );

    var jawOpen = blendshapeScore(categories, 'jawOpen');
    var mouthAperture = clamp(jawOpen, 0.0, 1.0);

    var angles =
      result.facialTransformationMatrixes &&
      result.facialTransformationMatrixes.length > 0
        ? extractHeadAnglesFromMatrix(result.facialTransformationMatrixes[0])
        : { pitch: 0.0, yaw: 0.0, roll: 0.0 };

    return JSON.stringify({
      elapsedMs: elapsedMs || 0,
      faceDetected: true,
      frameLuma: safeLuma,
      faceScaleRatio: Number(faceH.toFixed(4)),
      faceWidthRatio: Number(faceW.toFixed(4)),
      centerOffsetX: Number(centerOffsetX.toFixed(4)),
      centerOffsetY: Number(centerOffsetY.toFixed(4)),
      smileProb: Number(smileProb.toFixed(4)),
      duchenneCheekRaise: Number(duchenneCheck.toFixed(4)),
      leftEyeOpen: Number(leftEyeOpen.toFixed(4)),
      rightEyeOpen: Number(rightEyeOpen.toFixed(4)),
      headPitch: Number(angles.pitch.toFixed(2)),
      headYaw: Number(angles.yaw.toFixed(2)),
      headRoll: Number(angles.roll.toFixed(2)),
      browGapRatio: Number(browGapRatio.toFixed(4)),
      browTensionIndex: Number(browTensionIndex.toFixed(4)),
      mouthAperture: Number(mouthAperture.toFixed(4)),
    });
  }

  async function init() {
    if (landmarker) return true;
    if (initFailed) return false;
    if (initPromise) return initPromise;

    initPromise = (async function () {
      try {
        var visionMod = await import(VISION_BUNDLE_URL);
        var filesetResolver = await visionMod.FilesetResolver.forVisionTasks(
          VISION_WASM_ROOT
        );
        landmarker = await visionMod.FaceLandmarker.createFromOptions(
          filesetResolver,
          {
            baseOptions: {
              modelAssetPath: FACE_MODEL_URL,
              delegate: 'GPU',
            },
            runningMode: 'IMAGE',
            numFaces: 1,
            outputFaceBlendshapes: true,
            outputFacialTransformationMatrixes: true,
            minFaceDetectionConfidence: 0.45,
            minFacePresenceConfidence: 0.45,
            minTrackingConfidence: 0.45,
          }
        );
        return true;
      } catch (_gpuErr) {
        try {
          var visionModCpu = await import(VISION_BUNDLE_URL);
          var resolverCpu = await visionModCpu.FilesetResolver.forVisionTasks(
            VISION_WASM_ROOT
          );
          landmarker = await visionModCpu.FaceLandmarker.createFromOptions(
            resolverCpu,
            {
              baseOptions: {
                modelAssetPath: FACE_MODEL_URL,
                delegate: 'CPU',
              },
              runningMode: 'IMAGE',
              numFaces: 1,
              outputFaceBlendshapes: true,
              outputFacialTransformationMatrixes: true,
            }
          );
          return true;
        } catch (_cpuErr) {
          initFailed = true;
          landmarker = null;
          return false;
        }
      }
    })();

    return initPromise;
  }

  function isReady() {
    return !!landmarker;
  }

  function analyzeActiveVideoElement(elapsedMs) {
    try {
      var now = performance.now();
      if (now - lastAnalyzeMs < MIN_INTERVAL_MS) return null;
      if (!landmarker) {
        if (!initPromise && !initFailed) {
          init();
        }
        return null;
      }
      var video = findActiveCameraVideo();
      if (!video) return null;
      lastAnalyzeMs = now;

      if (!scratchCanvas) {
        scratchCanvas = document.createElement('canvas');
        scratchCtx = scratchCanvas.getContext('2d', {
          willReadFrequently: true,
        });
      }
      var targetW = 320;
      var targetH = Math.max(
        180,
        Math.round((video.videoHeight / Math.max(1, video.videoWidth)) * targetW)
      );
      if (scratchCanvas.width !== targetW || scratchCanvas.height !== targetH) {
        scratchCanvas.width = targetW;
        scratchCanvas.height = targetH;
      }
      if (!scratchCtx) return null;
      scratchCtx.drawImage(video, 0, 0, targetW, targetH);
      var frameLuma = 0.55;
      try {
        var imgData = scratchCtx.getImageData(0, 0, targetW, targetH).data;
        var totalPx = targetW * targetH;
        var stride = Math.max(1, Math.floor(totalPx / 64));
        var lumaSum = 0.0;
        var lumaCount = 0;
        for (var p = 0; p < totalPx && lumaCount < 64; p += stride) {
          var off = p * 4;
          lumaSum +=
            0.299 * imgData[off] +
            0.587 * imgData[off + 1] +
            0.114 * imgData[off + 2];
          lumaCount++;
        }
        if (lumaCount > 0) {
          frameLuma = clamp(lumaSum / lumaCount / 255.0, 0.0, 1.0);
        }
      } catch (_lumaErr) {}
      var result = landmarker.detect(scratchCanvas);
      return buildSampleFromResult(result, elapsedMs, frameLuma);
    } catch (_err) {
      return null;
    }
  }

  function dispose() {
    stopMicMonitor();
    try {
      if (landmarker && typeof landmarker.close === 'function') {
        landmarker.close();
      }
    } catch (_e) {}
    landmarker = null;
    initPromise = null;
    scratchCanvas = null;
    scratchCtx = null;
  }

  window.actLikeItMediaPipe = {
    init: init,
    isReady: isReady,
    analyzeActiveVideoElement: analyzeActiveVideoElement,
    startMicMonitor: startMicMonitor,
    readLiveAudioDb: readLiveAudioDb,
    stopMicMonitor: stopMicMonitor,
    dispose: dispose,
  };
})();
