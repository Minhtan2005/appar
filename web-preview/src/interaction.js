//
//  interaction.js - Three.js Scene, Pinch Grab, Two-Hand Scale, Head Tracking
//  AR Hand Interaction Web Preview
//

import * as THREE from 'three';
import { MascotDroid } from './mascot.js';

export class SceneInteractionManager {
  constructor(containerElement) {
    this.container = containerElement;

    // Three.js Components
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(
      45,
      window.innerWidth / window.innerHeight,
      0.1,
      100
    );
    this.camera.position.set(0, 1.8, 4.2);
    this.camera.lookAt(0, 0.6, 0);

    this.renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true });
    this.renderer.setSize(window.innerWidth, window.innerHeight);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFSoftShadowMap;
    this.container.appendChild(this.renderer.domElement);

    // Virtual Table / Ground Plane (để raycast di chuyển robot trên mặt phẳng)
    const floorGeo = new THREE.PlaneGeometry(20, 20);
    const floorMat = new THREE.MeshBasicMaterial({ visible: false });
    this.floorPlane = new THREE.Mesh(floorGeo, floorMat);
    this.floorPlane.rotation.x = -Math.PI / 2;
    this.floorPlane.position.y = 0;
    this.scene.add(this.floorPlane);

    // Ánh sáng PBR chân thực
    this.setupLighting();

    // Robot Mascot
    this.mascot = new MascotDroid();
    this.scene.add(this.mascot.root);
    this.isMascotPlaced = false;
    this.isCharacterSelected = false;
    this.isDragging = false;
    this.isHovered = false;

    // Raycasting & Tái sử dụng Vector (Zero GC allocation)
    this.raycaster = new THREE.Raycaster();
    this._tempNDC = new THREE.Vector2();
    this._tempVec3 = new THREE.Vector3();
    this._charScreenPos = new THREE.Vector3();

    // Gesture State Machine
    this.interactionMode = 'move'; // 'move' | 'rotate'
    this.lastPinchPoint = null;
    this.lastPrimaryGesture = 'none';
    this.modeSwitchCooldown = 0;
    this.lastSpawnTime = 0;
    this.spawnCooldown = 1800; // ms

    // Hand Rotation Smoothing
    this.targetRotationY = 0;
    this.rotationVelocity = 0;
    this.maxAngularVelocity = 0.08; // Giới hạn vận tốc góc tránh giật

    // Two-Hand Scaling
    this.isScaling = false;
    this.initialTwoHandDistance = null;
    this.initialScale = 0.85;
    this.minScale = 0.4;
    this.maxScale = 2.0;

    // Legacy Debug Blocks
    this.legacyCubes = [];

    // Clock
    this.clock = new THREE.Clock();

    // Callbacks cho UI
    this.onStateChange = null;
    this.onNotification = null;

    // Resize handler
    window.addEventListener('resize', () => this.onWindowResize());
  }

  setupLighting() {
    // Ánh sáng môi trường
    const ambientLight = new THREE.AmbientLight(0xffffff, 0.95);
    this.scene.add(ambientLight);

    // Ánh sáng chiếu chính (Directional Light với bóng đổ mềm)
    const dirLight = new THREE.DirectionalLight(0xffffff, 1.8);
    dirLight.position.set(2, 5, 3);
    dirLight.castShadow = true;
    dirLight.shadow.mapSize.width = 1024;
    dirLight.shadow.mapSize.height = 1024;
    dirLight.shadow.camera.near = 0.5;
    dirLight.shadow.camera.far = 15;
    dirLight.shadow.camera.left = -3;
    dirLight.shadow.camera.right = 3;
    dirLight.shadow.camera.top = 3;
    dirLight.shadow.camera.bottom = -3;
    dirLight.shadow.bias = -0.0005;
    this.scene.add(dirLight);

    // Đèn phụ nhẹ
    const fillLight = new THREE.DirectionalLight(0x6699ff, 0.6);
    fillLight.position.set(-3, 2, 2);
    this.scene.add(fillLight);
  }

  onWindowResize() {
    this.camera.aspect = window.innerWidth / window.innerHeight;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(window.innerWidth, window.innerHeight);
  }

  screenToNDC(normX, normY) {
    this._tempNDC.set(normX * 2 - 1, -(normY * 2 - 1));
    return this._tempNDC;
  }

  raycastFloor(ndc) {
    this.raycaster.setFromCamera(ndc, this.camera);
    const intersects = this.raycaster.intersectObject(this.floorPlane);
    if (intersects.length > 0) {
      return intersects[0].point;
    }
    return null;
  }

  // MARK: - Advanced Multi-Hand Interaction Engine
  processHandsInteraction(hands, twoHandDistance) {
    const now = performance.now();

    // 1. Kiểm tra Two-Hand Scaling (Phóng to / Thu nhỏ bằng 2 tay)
    if (hands.length >= 2 && twoHandDistance) {
      this.handleTwoHandScaling(twoHandDistance);
      // Khi đang phóng to thu nhỏ bằng 2 tay, ưu tiên tính năng này
      if (this.isScaling) {
        return;
      }
    } else {
      this.isScaling = false;
      this.initialTwoHandDistance = null;
    }

    // 2. Nếu không phát hiện bàn tay nào
    if (hands.length === 0) {
      if (this.isCharacterSelected || this.isDragging) {
        this.endInteraction();
      }
      this.isHovered = false;
      this.mascot.setHighlighted(false);
      this.lastPrimaryGesture = 'none';
      return;
    }

    // Chọn bàn tay chính (ưu tiên tay đang pinch hoặc tay gần robot nhất)
    const primaryHand = hands[0];
    const gesture = primaryHand.gesture;
    const pinchCenter = primaryHand.pinchCenter;
    const indexTip = primaryHand.indexTip;

    // 3. Head Tracking (Robot nhìn theo bàn tay thật)
    if (primaryHand.wrist) {
      const handNDC = this.screenToNDC(primaryHand.wrist.x, primaryHand.wrist.y);
      const handGroundPos = this.raycastFloor(handNDC);
      if (handGroundPos) {
        this.mascot.lookAtHand(handGroundPos.x, handGroundPos.y + 0.5, handGroundPos.z);
      }
    }

    // 4. Phản ứng chạm/chọc gần đầu robot (Poke / Touch Head Reaction)
    if (indexTip) {
      const indexNDC = this.screenToNDC(indexTip.x, indexTip.y);
      this.checkHeadPokeReaction(indexNDC);
    }

    // 5. Hover Detection (khi tay đến gần robot mà chưa chụm tay)
    if (pinchCenter && !this.isCharacterSelected) {
      this.checkHoverFeedback(pinchCenter);
    }

    // 6. Cử chỉ chữ V (Victory): Đổi chế độ Di chuyển ↔ Xoay
    if (gesture === 'victory' && this.lastPrimaryGesture !== 'victory' && (now - this.modeSwitchCooldown > 800)) {
      this.modeSwitchCooldown = now;
      this.toggleInteractionMode();
      this.lastPrimaryGesture = gesture;
      return;
    }

    // 7. Nắm tay (Closed Fist): Dừng / Hủy thao tác
    if (gesture === 'fist') {
      if (this.lastPrimaryGesture !== 'fist') {
        this.endInteraction();
        this.notify('Đã dừng và hủy thao tác.');
      }
      this.lastPrimaryGesture = gesture;
      return;
    }

    // 8. Xòe bàn tay (Open Palm): Triệu hồi / Đặt lại vị trí robot
    if (gesture === 'openPalm') {
      if ((!this.isMascotPlaced || this.lastPrimaryGesture !== 'openPalm') && (now - this.lastSpawnTime > this.spawnCooldown)) {
        this.lastSpawnTime = now;
        const targetPt = primaryHand.wrist || { x: 0.5, y: 0.65 };
        this.spawnOrMoveMascot(targetPt.x, targetPt.y);
      }
      this.lastPrimaryGesture = gesture;
      return;
    }

    // 9. Chụm ngón tay (Pinch Grab & Move / Rotate)
    if (gesture === 'pinch' && pinchCenter) {
      this.handlePinch(pinchCenter);
    } else if (this.lastPrimaryGesture === 'pinch' && gesture !== 'pinch') {
      // Thả chụm tay -> kết thúc thao tác hạ xuống sàn
      this.endInteraction();
    }

    this.lastPrimaryGesture = gesture;
  }

  // Two-Hand Scaling
  handleTwoHandScaling(distance) {
    if (!this.initialTwoHandDistance) {
      // Bắt đầu đo khoảng cách ban đầu
      this.initialTwoHandDistance = distance;
      this.initialScale = this.mascot.root.scale.x;
      this.isScaling = true;
      this.notify('🔍 Đang phóng to / thu nhỏ bằng 2 tay');
      return;
    }

    const deltaRatio = distance / this.initialTwoHandDistance;
    const targetScale = THREE.MathUtils.clamp(
      this.initialScale * deltaRatio,
      this.minScale,
      this.maxScale
    );

    // Lerp scale mượt mà
    const currentScale = this.mascot.root.scale.x;
    const smoothScale = currentScale + (targetScale - currentScale) * 0.25;
    this.mascot.root.scale.set(smoothScale, smoothScale, smoothScale);
    this.emitState();
  }

  // Hover Feedback khi tay đến gần
  checkHoverFeedback(pinchCenter) {
    const ndc = this.screenToNDC(pinchCenter.x, pinchCenter.y);
    const charScreenPos = this._charScreenPos.copy(this.mascot.root.position).project(this.camera);
    const dist2D = Math.hypot(ndc.x - charScreenPos.x, ndc.y - charScreenPos.y);

    if (dist2D < 0.4) {
      if (!this.isHovered) {
        this.isHovered = true;
        this.mascot.setHighlighted(true, true); // Highlight xanh dương nhẹ (hover)
      }
    } else {
      if (this.isHovered) {
        this.isHovered = false;
        this.mascot.setHighlighted(false);
      }
    }
  }

  // Kiểm tra ngón trỏ chọc gần đầu robot
  checkHeadPokeReaction(indexNDC) {
    this._tempVec3.set(0, 1.35 * this.mascot.root.scale.y, 0).add(this.mascot.root.position);
    const headScreenPos = this._tempVec3.project(this.camera);
    const distToHead = Math.hypot(indexNDC.x - headScreenPos.x, indexNDC.y - headScreenPos.y);

    if (distToHead < 0.18) {
      this.mascot.pokeReaction();
    }
  }

  // Triệu hồi Robot kèm Particle Effect
  spawnOrMoveMascot(normX, normY) {
    const ndc = this.screenToNDC(normX, normY);
    const groundPoint = this.raycastFloor(ndc);
    const targetPos = groundPoint || new THREE.Vector3(0, 0, 0);

    this.mascot.root.position.copy(targetPos);
    this.mascot.setHeld(false);
    this.mascot.triggerSummonEffect(); // Hạt bùng nổ từ sàn
    this.mascot.playAnimation('wave');
    this.isMascotPlaced = true;

    this.notify('Nhân vật đã xuất hiện! Hãy chụm ngón để điều khiển.');
    this.emitState();
  }

  // Xử lý Pinch Grab & Rotate
  handlePinch(pinchCenter) {
    const ndc = this.screenToNDC(pinchCenter.x, pinchCenter.y);

    // Nếu chưa chọn, kiểm tra hit để chọn và nhấc lên
    if (!this.isCharacterSelected) {
      const charScreenPos = this._charScreenPos.copy(this.mascot.root.position).project(this.camera);
      const dist2D = Math.hypot(ndc.x - charScreenPos.x, ndc.y - charScreenPos.y);

      this.raycaster.setFromCamera(ndc, this.camera);
      const intersects = this.raycaster.intersectObjects(this.mascot.root.children, true);

      if (intersects.length > 0 || dist2D < 0.35) {
        this.isCharacterSelected = true;
        this.isDragging = true;
        this.mascot.setHeld(true); // Nhấc bổng robot lên nhẹ
        this.mascot.setHighlighted(true, false); // Vòng sáng xanh neon rực rỡ
        this.lastPinchPoint = { ...pinchCenter };
        this.targetRotationY = this.mascot.root.rotation.y;
        this.notify(`Đã cầm robot! Giữ chụm để ${this.interactionMode === 'move' ? 'Di chuyển' : 'Xoay 360°'}.`);
        this.emitState();
      }
      return;
    }

    // Đang giữ Pinch & đã chọn:
    if (!this.lastPinchPoint) {
      this.lastPinchPoint = { ...pinchCenter };
      return;
    }

    if (this.interactionMode === 'move') {
      const groundPos = this.raycastFloor(ndc);
      if (groundPos) {
        const dx = groundPos.x - this.mascot.root.position.x;
        const dz = groundPos.z - this.mascot.root.position.z;

        if (Math.hypot(dx, dz) > 0.04) {
          const angle = Math.atan2(dx, dz);
          this.targetRotationY = angle;
          this.mascot.playAnimation('walk');
        }

        // Lerp mượt mà vị trí
        this.mascot.root.position.x += (groundPos.x - this.mascot.root.position.x) * 0.35;
        this.mascot.root.position.z += (groundPos.z - this.mascot.root.position.z) * 0.35;
      }
    } else if (this.interactionMode === 'rotate') {
      const deltaX = (pinchCenter.x - this.lastPinchPoint.x) * window.innerWidth;
      const sensitivity = 0.015;
      const rawDelta = deltaX * sensitivity;

      // Giới hạn vận tốc góc tránh giật
      const clampedDelta = THREE.MathUtils.clamp(rawDelta, -this.maxAngularVelocity, this.maxAngularVelocity);
      this.targetRotationY += clampedDelta;
    }

    this.lastPinchPoint = { ...pinchCenter };
  }

  endInteraction() {
    if (this.isDragging) {
      this.isDragging = false;
      this.mascot.setHeld(false); // Hạ robot xuống sàn với hiệu ứng tiếp đất
      this.mascot.playAnimation('idle');
    }
    this.isCharacterSelected = false;
    this.isHovered = false;
    this.isScaling = false;
    this.mascot.setHighlighted(false);
    this.lastPinchPoint = null;
    this.emitState();
  }

  toggleInteractionMode() {
    this.interactionMode = this.interactionMode === 'move' ? 'rotate' : 'move';
    this.notify(`Đã đổi sang chế độ: ${this.interactionMode === 'move' ? 'Di chuyển' : 'Xoay 360°'}`);
    this.emitState();
  }

  resetPosition() {
    this.spawnOrMoveMascot(0.5, 0.65);
  }

  spawnLegacyCube() {
    const geo = new THREE.BoxGeometry(0.5, 0.5, 0.5);
    const mat = new THREE.MeshStandardMaterial({
      color: 0xff2244,
      metalness: 0.9,
      roughness: 0.2
    });
    const cube = new THREE.Mesh(geo, mat);
    cube.castShadow = true;
    cube.position.set((Math.random() - 0.5) * 1.5, 0.25, (Math.random() - 0.5) * 1.0);
    this.scene.add(cube);
    this.legacyCubes.push(cube);
    this.notify('Đã tạo khối lập phương đỏ (Legacy Debug)');
  }

  notify(msg) {
    if (this.onNotification) this.onNotification(msg);
  }

  emitState() {
    if (this.onStateChange) {
      this.onStateChange({
        mode: this.interactionMode,
        isPlaced: this.isMascotPlaced,
        isSelected: this.isCharacterSelected,
        isScaling: this.isScaling,
        scale: this.mascot.root.scale.x
      });
    }
  }

  render() {
    const delta = this.clock.getDelta();

    // Xoay robot mượt mà về targetRotationY (Rotation Damping)
    if (Math.abs(this.targetRotationY - this.mascot.root.rotation.y) > 0.001) {
      this.mascot.root.rotation.y += (this.targetRotationY - this.mascot.root.rotation.y) * Math.min(delta * 10.0, 1.0);
    }

    this.mascot.update(delta);
    this.renderer.render(this.scene, this.camera);
  }
}
