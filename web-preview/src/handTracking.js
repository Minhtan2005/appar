//
//  handTracking.js - MediaPipe 2 Hands, Hand Occlusion Mask, Gesture Classifier
//  AR Hand Interaction Web Preview
//

import { FilesetResolver, HandLandmarker } from '@mediapipe/tasks-vision';

export class HandTracker {
  constructor() {
    this.handLandmarker = null;
    this.isReady = false;

    // Smoothing & Debounce cho 2 bàn tay
    this.handsHistory = [
      { previousPinchCenter: null, gestureHistory: [], currentStableGesture: 'none', lastChangeTime: 0 },
      { previousPinchCenter: null, gestureHistory: [], currentStableGesture: 'none', lastChangeTime: 0 }
    ];
    this.historyCapacity = 5;
    this.gestureCooldown = 320; // ms

    // Hiệu năng
    this.lastInferenceTimeMs = 0;
  }

  async initialize() {
    const vision = await FilesetResolver.forVisionTasks(
      'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@latest/wasm'
    );

    this.handLandmarker = await HandLandmarker.createFromOptions(vision, {
      baseOptions: {
        modelAssetPath:
          'https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/1/hand_landmarker.task',
        delegate: 'GPU'
      },
      runningMode: 'VIDEO',
      numHands: 2 // Nhận diện tối đa 2 bàn tay đồng thời
    });

    this.isReady = true;
    console.log('✅ MediaPipe HandLandmarker (2 Hands) ready!');
  }

  detect(videoElement, timestamp, isMirrored = false) {
    if (!this.isReady || !this.handLandmarker) return null;

    const t0 = performance.now();
    let results = null;
    try {
      results = this.handLandmarker.detectForVideo(videoElement, timestamp);
    } catch (err) {
      return null;
    }
    this.lastInferenceTimeMs = Math.round(performance.now() - t0);

    if (!results || !results.landmarks || results.landmarks.length === 0) {
      this.resetHistory();
      return { hands: [], twoHandDistance: null, latencyMs: this.lastInferenceTimeMs };
    }

    const processedHands = [];

    for (let h = 0; h < Math.min(results.landmarks.length, 2); h++) {
      const rawLandmarks = results.landmarks[h];
      const hState = this.handsHistory[h];

      // Đảo trục X nếu bật chế độ gương (mirrored)
      const landmarks = rawLandmarks.map(pt => ({
        x: isMirrored ? (1.0 - pt.x) : pt.x,
        y: pt.y,
        z: pt.z
      }));

      // Điểm Pinch Center giữa ngón cái (4) và ngón trỏ (8)
      const thumbTip = landmarks[4];
      const indexTip = landmarks[8];
      const rawPinchX = (thumbTip.x + indexTip.x) / 2.0;
      const rawPinchY = (thumbTip.y + indexTip.y) / 2.0;

      let pinchCenter = { x: rawPinchX, y: rawPinchY };
      if (hState.previousPinchCenter) {
        const alpha = 0.65;
        pinchCenter = {
          x: alpha * rawPinchX + (1 - alpha) * hState.previousPinchCenter.x,
          y: alpha * rawPinchY + (1 - alpha) * hState.previousPinchCenter.y
        };
      }
      hState.previousPinchCenter = pinchCenter;

      // Phân loại cử chỉ và lọc debounce
      const rawGesture = this.classifyGesture(landmarks);
      const stableGesture = this.filterGesture(rawGesture, hState);

      processedHands.push({
        id: h,
        gesture: stableGesture,
        landmarks,
        pinchCenter,
        wrist: landmarks[0],
        indexTip: landmarks[8]
      });
    }

    // Tính khoảng cách giữa 2 bàn tay (nếu phát hiện cả 2 tay)
    let twoHandDistance = null;
    if (processedHands.length >= 2) {
      const p1 = processedHands[0].pinchCenter || processedHands[0].wrist;
      const p2 = processedHands[1].pinchCenter || processedHands[1].wrist;
      twoHandDistance = Math.hypot(p1.x - p2.x, p1.y - p2.y);
    }

    return {
      hands: processedHands,
      twoHandDistance,
      latencyMs: this.lastInferenceTimeMs
    };
  }

  resetHistory() {
    for (const h of this.handsHistory) {
      h.gestureHistory = [];
      h.previousPinchCenter = null;
      h.currentStableGesture = 'none';
    }
  }

  classifyGesture(pts) {
    const wrist = pts[0];
    const thumbTip = pts[4];
    const indexTip = pts[8];
    const middleTip = pts[12];
    const ringTip = pts[16];
    const littleTip = pts[20];

    const indexPIP = pts[6];
    const middlePIP = pts[10];
    const ringPIP = pts[14];
    const littlePIP = pts[18];

    // 1. Pinch
    const pinchDist = Math.hypot(thumbTip.x - indexTip.x, thumbTip.y - indexTip.y);
    if (pinchDist < 0.082) {
      return 'pinch';
    }

    const isExtended = (tip, pip) => {
      const distTip = Math.hypot(tip.x - wrist.x, tip.y - wrist.y);
      const distPip = Math.hypot(pip.x - wrist.x, pip.y - wrist.y);
      return distTip > distPip * 1.15;
    };

    const isIndex = isExtended(indexTip, indexPIP);
    const isMiddle = isExtended(middleTip, middlePIP);
    const isRing = isExtended(ringTip, ringPIP);
    const isLittle = isExtended(littleTip, littlePIP);

    // 2. Victory: Trỏ & Giữa duỗi thẳng, Áp út & Út gập
    if (isIndex && isMiddle && !isRing && !isLittle) {
      const separation = Math.hypot(indexTip.x - middleTip.x, indexTip.y - middleTip.y);
      if (separation > 0.03) {
        return 'victory';
      }
    }

    // 3. Fist: Cả 4 ngón đều gập
    if (!isIndex && !isMiddle && !isRing && !isLittle) {
      return 'fist';
    }

    // 4. Open Palm: Cả 4 ngón duỗi, ngón cái xòe
    if (isIndex && isMiddle && isRing && isLittle) {
      const thumbDist = Math.hypot(thumbTip.x - wrist.x, thumbTip.y - wrist.y);
      if (thumbDist > 0.18) {
        return 'openPalm';
      }
    }

    return 'none';
  }

  filterGesture(currentGesture, hState) {
    hState.gestureHistory.push(currentGesture);
    if (hState.gestureHistory.length > this.historyCapacity) {
      hState.gestureHistory.shift();
    }

    const counts = {};
    for (const g of hState.gestureHistory) {
      counts[g] = (counts[g] || 0) + 1;
    }

    let dominant = 'none';
    let maxCount = 0;
    for (const [g, count] of Object.entries(counts)) {
      if (count > maxCount) {
        maxCount = count;
        dominant = g;
      }
    }

    if (maxCount >= 3 && dominant !== hState.currentStableGesture) {
      const now = performance.now();
      if (now - hState.lastChangeTime >= this.gestureCooldown) {
        hState.currentStableGesture = dominant;
        hState.lastChangeTime = now;
      }
    }

    return hState.currentStableGesture;
  }

  // Vẽ Skeleton lên Canvas Debug
  drawSkeleton(ctx, hands, width, height) {
    ctx.clearRect(0, 0, width, height);
    if (!hands || hands.length === 0) return;

    const connections = [
      [0, 1], [1, 2], [2, 3], [3, 4],
      [0, 5], [5, 6], [6, 7], [7, 8],
      [0, 9], [9, 10], [10, 11], [11, 12],
      [0, 13], [13, 14], [14, 15], [15, 16],
      [0, 17], [17, 18], [18, 19], [19, 20]
    ];

    hands.forEach((hand, idx) => {
      const pts = hand.landmarks;
      const color = idx === 0 ? 'rgba(0, 255, 136, 0.85)' : 'rgba(10, 180, 255, 0.85)';

      ctx.lineWidth = 3;
      ctx.strokeStyle = color;
      for (const [i, j] of connections) {
        ctx.beginPath();
        ctx.moveTo(pts[i].x * width, pts[i].y * height);
        ctx.addLineTo(pts[j].x * width, pts[j].y * height);
        ctx.stroke();
      }

      ctx.fillStyle = '#ffffff';
      for (const pt of pts) {
        ctx.beginPath();
        ctx.arc(pt.x * width, pt.y * height, 4, 0, Math.PI * 2);
        ctx.fill();
      }

      if (hand.pinchCenter) {
        const px = hand.pinchCenter.x * width;
        const py = hand.pinchCenter.y * height;

        ctx.beginPath();
        ctx.arc(px, py, 14, 0, Math.PI * 2);
        ctx.strokeStyle = '#00ffcc';
        ctx.lineWidth = 3;
        ctx.stroke();

        ctx.beginPath();
        ctx.arc(px, py, 6, 0, Math.PI * 2);
        ctx.fillStyle = '#ffffff';
        ctx.fill();
      }
    });
  }

  // MARK: - Hand Occlusion Mask Generation (Cắt trực tiếp từ camera thật)
  renderOcclusionMask(ctx, hands, videoElement, width, height, isMirrored) {
    if (!ctx) return;
    ctx.clearRect(0, 0, width, height);
    if (!hands || hands.length === 0) return;

    // Tạo mặt nạ bằng Path nối 21 khớp bàn tay thật
    ctx.save();

    for (const hand of hands) {
      const pts = hand.landmarks;

      // Vẽ các ngón tay dạng capsule dày (đường kính thực tế ngón tay ~ 24px)
      ctx.beginPath();
      const fingerChains = [
        [0, 1, 2, 3, 4],
        [0, 5, 6, 7, 8],
        [0, 9, 10, 11, 12],
        [0, 13, 14, 15, 16],
        [0, 17, 18, 19, 20]
      ];

      for (const chain of fingerChains) {
        for (let i = 0; i < chain.length - 1; i++) {
          const p1 = pts[chain[i]];
          const p2 = pts[chain[i + 1]];
          ctx.moveTo(p1.x * width, p1.y * height);
          ctx.lineTo(p2.x * width, p2.y * height);
        }
      }

      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.lineWidth = 34; // Độ dày tương đương ngón tay thực
      ctx.strokeStyle = 'white';
      ctx.stroke();

      // Vẽ lòng bàn tay (Palm Polygon)
      ctx.beginPath();
      const palmIndices = [0, 1, 5, 9, 13, 17];
      ctx.moveTo(pts[palmIndices[0]].x * width, pts[palmIndices[0]].y * height);
      for (let i = 1; i < palmIndices.length; i++) {
        const p = pts[palmIndices[i]];
        ctx.lineTo(p.x * width, p.y * height);
      }
      ctx.closePath();
      ctx.fillStyle = 'white';
      ctx.fill();
    }

    // Clip theo mặt nạ bàn tay và vẽ video camera thật lên trên
    ctx.globalCompositeOperation = 'source-in';
    ctx.save();
    if (isMirrored) {
      ctx.scale(-1, 1);
      ctx.drawImage(videoElement, -width, 0, width, height);
    } else {
      ctx.drawImage(videoElement, 0, 0, width, height);
    }
    ctx.restore();

    ctx.restore();
  }
}
