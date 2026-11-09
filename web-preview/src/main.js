//
//  main.js - AR Hand Interaction Web Preview
//

import { SceneInteractionManager } from './interaction.js';
import { HandTracker } from './handTracking.js';

// DOM Elements
const videoEl = document.getElementById('camera-video');
const threeContainer = document.getElementById('three-canvas-container');
const occlusionCanvas = document.getElementById('occlusion-canvas');
const occlusionCtx = occlusionCanvas.getContext('2d');
const debugCanvas = document.getElementById('debug-canvas');
const debugCtx = debugCanvas.getContext('2d');

const statusDot = document.getElementById('status-dot');
const statusText = document.getElementById('status-text');
const cameraSelect = document.getElementById('camera-select');
const btnFlip = document.getElementById('btn-flip');
const btnDebug = document.getElementById('btn-debug');
const btnHelp = document.getElementById('btn-help');
const helpModal = document.getElementById('help-modal');
const btnCloseHelp = document.getElementById('btn-close-help');
const toastBanner = document.getElementById('toast-banner');

const perfStats = document.getElementById('perf-stats');
const fpsCounter = document.getElementById('fps-counter');
const latencyCounter = document.getElementById('latency-counter');
const handsCounter = document.getElementById('hands-counter');

const gestureIcon = document.getElementById('gesture-icon');
const gestureTitle = document.getElementById('gesture-title');
const gestureDesc = document.getElementById('gesture-desc');
const selectedBadge = document.getElementById('selected-badge');

const btnModeBadge = document.getElementById('btn-mode-badge');
const modeIcon = document.getElementById('mode-icon');
const modeText = document.getElementById('mode-text');

const debugRow = document.getElementById('debug-row');
const toggleSkeleton = document.getElementById('toggle-skeleton');
const toggleOcclusion = document.getElementById('toggle-occlusion');
const btnSpawnCube = document.getElementById('btn-spawn-cube');

const btnSummon = document.getElementById('btn-summon');
const btnSummonLabel = document.getElementById('btn-summon-label');
const btnAnimMenu = document.getElementById('btn-anim-menu');
const animMenu = document.getElementById('anim-menu');
const btnToggleMode = document.getElementById('btn-toggle-mode');
const btnModeIcon = document.getElementById('btn-mode-icon');
const btnModeLabel = document.getElementById('btn-mode-label');

// State
let isMirrored = true;
let isDebugMode = false;
let currentStream = null;

// Performance Tracking
let frameCount = 0;
let lastFpsUpdateTime = performance.now();
let currentFPS = 60;

// Khởi tạo Scene & HandTracker
const sceneManager = new SceneInteractionManager(threeContainer);
const handTracker = new HandTracker();

// Bảng từ điển cử chỉ sang tiếng Việt
const GESTURE_DICTIONARY = {
  none: {
    icon: '👋',
    title: 'Không có',
    desc: 'Đưa bàn tay trước camera máy tính'
  },
  openPalm: {
    icon: '👋',
    title: 'Xòe bàn tay (Open Palm)',
    desc: 'Triệu hồi / Đặt lại vị trí robot Mascot'
  },
  pinch: {
    icon: '👌',
    title: 'Chụm ngón tay (Pinch)',
    desc: 'Cầm nhấc & Kéo di chuyển hoặc Xoay 360°'
  },
  victory: {
    icon: '✌️',
    title: 'Cử chỉ chữ V (Victory)',
    desc: 'Đổi chế độ Di chuyển ↔ Xoay 360°'
  },
  fist: {
    icon: '✊',
    title: 'Nắm tay (Closed Fist)',
    desc: 'Dừng & Hủy thao tác'
  }
};

// MARK: - Toast Helper
let toastTimeout = null;
function showToast(text) {
  toastBanner.textContent = text;
  toastBanner.style.display = 'block';
  if (toastTimeout) clearTimeout(toastTimeout);
  toastTimeout = setTimeout(() => {
    toastBanner.style.display = 'none';
  }, 2500);
}

sceneManager.onNotification = (msg) => showToast(msg);

// Cập nhật trạng thái tương tác lên UI
sceneManager.onStateChange = (state) => {
  btnSummonLabel.textContent = state.isPlaced ? 'Đặt lại vị trí' : 'Triệu hồi';

  if (state.isScaling) {
    selectedBadge.textContent = `• Đang phóng to/thu nhỏ (${Math.round(state.scale * 100)}%)`;
    selectedBadge.style.color = '#ff9500';
    selectedBadge.style.display = 'inline';
  } else if (state.isSelected) {
    selectedBadge.textContent = '• Đang cầm nhấc robot';
    selectedBadge.style.color = '#34c759';
    selectedBadge.style.display = 'inline';
  } else {
    selectedBadge.style.display = 'none';
  }

  if (state.mode === 'rotate') {
    btnModeBadge.className = 'mode-badge rotate';
    modeIcon.textContent = '🔄';
    modeText.textContent = 'Xoay 360°';
    btnToggleMode.className = 'action-btn purple';
    btnModeIcon.textContent = '🔄';
    btnModeLabel.textContent = 'Xoay 360°';
  } else {
    btnModeBadge.className = 'mode-badge';
    modeIcon.textContent = '↔';
    modeText.textContent = 'Di chuyển';
    btnToggleMode.className = 'action-btn success';
    btnModeIcon.textContent = '↔';
    btnModeLabel.textContent = 'Di chuyển';
  }
};

// MARK: - Camera Setup
async function getCameraDevices() {
  try {
    const devices = await navigator.mediaDevices.enumerateDevices();
    const videoDevices = devices.filter(d => d.kind === 'videoinput');
    cameraSelect.innerHTML = '';

    videoDevices.forEach((device, index) => {
      const option = document.createElement('option');
      option.value = device.deviceId;
      option.text = device.label || `Camera ${index + 1}`;
      cameraSelect.appendChild(option);
    });

    cameraSelect.style.display = videoDevices.length > 1 ? 'block' : 'none';
  } catch (err) {
    console.warn('Could not enumerate devices:', err);
  }
}

async function startCamera(deviceId = null) {
  if (currentStream) {
    currentStream.getTracks().forEach(track => track.stop());
  }

  const constraints = {
    video: {
      width: { ideal: 1280 },
      height: { ideal: 720 },
      deviceId: deviceId ? { exact: deviceId } : undefined
    },
    audio: false
  };

  try {
    statusText.textContent = 'Đang mở webcam...';
    statusDot.style.backgroundColor = '#ff9500';

    currentStream = await navigator.mediaDevices.getUserMedia(constraints);
    videoEl.srcObject = currentStream;

    await new Promise((resolve) => {
      videoEl.onloadedmetadata = () => {
        videoEl.play();
        resolve();
      };
    });

    resizeCanvases();

    statusText.textContent = 'Desktop Camera Preview sẵn sàng';
    statusDot.style.backgroundColor = '#34c759';
    showToast('Webcam sẵn sàng! Xòe tay để triệu hồi robot.');

    await getCameraDevices();
  } catch (err) {
    console.error('Camera access error:', err);
    statusText.textContent = 'Lỗi truy cập camera: ' + err.message;
    statusDot.style.backgroundColor = '#ff3b30';
    showToast('Vui lòng cấp quyền truy cập webcam trên trình duyệt.');
  }
}

function resizeCanvases() {
  const w = window.innerWidth;
  const h = window.innerHeight;
  debugCanvas.width = w;
  debugCanvas.height = h;
  occlusionCanvas.width = w;
  occlusionCanvas.height = h;
}
window.addEventListener('resize', resizeCanvases);

// MARK: - UI Event Listeners
btnFlip.addEventListener('click', () => {
  isMirrored = !isMirrored;
  videoEl.classList.toggle('mirrored', isMirrored);
  showToast(isMirrored ? 'Đã bật chế độ gương' : 'Đã tắt chế độ gương');
});

cameraSelect.addEventListener('change', (e) => {
  startCamera(e.target.value);
});

btnDebug.addEventListener('click', () => {
  isDebugMode = !isDebugMode;
  btnDebug.classList.toggle('active', isDebugMode);
  debugRow.style.display = isDebugMode ? 'flex' : 'none';
  perfStats.style.display = isDebugMode ? 'block' : 'none';
  if (!isDebugMode) {
    debugCtx.clearRect(0, 0, debugCanvas.width, debugCanvas.height);
  }
  showToast(isDebugMode ? 'Đã bật chế độ Debug & Performance' : 'Đã tắt chế độ Debug');
});

btnHelp.addEventListener('click', () => helpModal.classList.add('open'));
btnCloseHelp.addEventListener('click', () => helpModal.classList.remove('open'));

btnSummon.addEventListener('click', () => sceneManager.resetPosition());
btnModeBadge.addEventListener('click', () => sceneManager.toggleInteractionMode());
btnToggleMode.addEventListener('click', () => sceneManager.toggleInteractionMode());

btnAnimMenu.addEventListener('click', (e) => {
  e.stopPropagation();
  animMenu.classList.toggle('show');
});

document.addEventListener('click', () => {
  animMenu.classList.remove('show');
});

animMenu.querySelectorAll('.dropdown-item').forEach(item => {
  item.addEventListener('click', (e) => {
    const anim = e.currentTarget.getAttribute('data-anim');
    sceneManager.mascot.playAnimation(anim);
    showToast(`Đang chạy hoạt ảnh: ${item.textContent}`);
  });
});

btnSpawnCube.addEventListener('click', () => sceneManager.spawnLegacyCube());

videoEl.classList.toggle('mirrored', isMirrored);

// MARK: - Main Animation & Hand Tracking Loop
let lastVideoTime = -1;

function loop() {
  requestAnimationFrame(loop);

  const now = performance.now();
  frameCount++;
  if (now - lastFpsUpdateTime >= 1000) {
    currentFPS = Math.round((frameCount * 1000) / (now - lastFpsUpdateTime));
    frameCount = 0;
    lastFpsUpdateTime = now;
    if (isDebugMode) {
      fpsCounter.textContent = `FPS: ${currentFPS}`;
    }
  }

  // 1. Hand Detection bằng MediaPipe (Hỗ trợ 2 bàn tay)
  if (videoEl.readyState >= 2 && videoEl.currentTime !== lastVideoTime) {
    lastVideoTime = videoEl.currentTime;

    const result = handTracker.detect(videoEl, now, isMirrored);
    if (result) {
      const hands = result.hands || [];

      if (isDebugMode) {
        latencyCounter.textContent = `Inference: ${result.latencyMs}ms`;
        handsCounter.textContent = `Tay: ${hands.length}`;
      }

      if (hands.length > 0) {
        // Cập nhật card cử chỉ của bàn tay chính
        const primaryGesture = hands[0].gesture;
        const gestureData = GESTURE_DICTIONARY[primaryGesture] || GESTURE_DICTIONARY.none;
        gestureIcon.textContent = gestureData.icon;
        gestureTitle.textContent = gestureData.title;
        gestureDesc.textContent = gestureData.desc;

        // Xử lý cử chỉ tương tác nâng cao (Pinch Grab, Scaling 2 tay, Head tracking)
        sceneManager.processHandsInteraction(hands, result.twoHandDistance);

        // Hand Occlusion Mask: Cắt bàn tay thật từ camera đè lên robot
        if (toggleOcclusion.checked) {
          handTracker.renderOcclusionMask(
            occlusionCtx,
            hands,
            videoEl,
            occlusionCanvas.width,
            occlusionCanvas.height,
            isMirrored
          );
        } else {
          occlusionCtx.clearRect(0, 0, occlusionCanvas.width, occlusionCanvas.height);
        }

        // Vẽ Hand Skeleton nếu bật Debug
        if (isDebugMode && toggleSkeleton.checked) {
          handTracker.drawSkeleton(debugCtx, hands, debugCanvas.width, debugCanvas.height);
        } else if (isDebugMode) {
          debugCtx.clearRect(0, 0, debugCanvas.width, debugCanvas.height);
        }
      } else {
        // Không có bàn tay nào trong khung hình
        gestureIcon.textContent = GESTURE_DICTIONARY.none.icon;
        gestureTitle.textContent = GESTURE_DICTIONARY.none.title;
        gestureDesc.textContent = GESTURE_DICTIONARY.none.desc;

        sceneManager.processHandsInteraction([], null);
        occlusionCtx.clearRect(0, 0, occlusionCanvas.width, occlusionCanvas.height);
        if (isDebugMode) {
          debugCtx.clearRect(0, 0, debugCanvas.width, debugCanvas.height);
        }
      }
    }
  }

  // 2. Render Three.js 3D Scene
  sceneManager.render();
}

// MARK: - Bootstrapping
async function init() {
  resizeCanvases();
  await startCamera();
  try {
    statusText.textContent = 'Đang tải mô hình MediaPipe...';
    await handTracker.initialize();
    statusText.textContent = 'Desktop Camera Preview sẵn sàng';
  } catch (err) {
    console.error('MediaPipe initialization failed:', err);
    statusText.textContent = 'Lỗi tải AI MediaPipe: ' + err.message;
  }
  loop();
}

init();
