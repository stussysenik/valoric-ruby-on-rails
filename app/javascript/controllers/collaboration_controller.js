import { Controller } from "@hotwired/stimulus";
import consumer from "../channels/consumer";

// Collaboration controller — drives the real-time block-based page builder.
// Protocol mirrors the Node collaboration-server.mjs with block extensions:
//   join -> snapshot+ready, op -> validate->append->broadcast, leave -> cleanup.
// Block ops: block_add, block_update, block_remove, block_reorder
export default class extends Controller {
  static values = {
    workspace: String,
    target: String,
    capacity: Number,
    token: String,
    seq: Number,
    homePageId: String
  };

  static targets = [
    "preview", "blockList", "targetSwitcher",
    "connection", "connectionLabel", "canvas"
  ];

  connect() {
    this.userId = this.#genUserId();
    this.userName = `guest-${this.userId.slice(0, 4)}`;
    this.remoteSeq = this.seqValue;
    this.blockCache = new Map();

    this.channel = consumer.subscriptions.create(
      { channel: "CollaborationChannel", workspace: this.workspaceValue },
      {
        connected: () => this.#onConnected(),
        disconnected: () => this.#onDisconnected(),
        received: (data) => this.#onReceived(data),
        rejected: () => this.#onRejected()
      }
    );
  }

  disconnect() {
    if (this.channel) {
      this.channel.unsubscribe();
      this.channel = null;
    }
  }

  // --- Block palette ---

  addBlock(event) {
    const type = event.currentTarget.dataset.blockType;
    this.channel.perform("op", { op: { kind: "block_add", block_type: type, content: {} } });
  }

  // --- Block field editing ---

  onBlockFieldChange(event) {
    const input = event.target;
    const editor = input.closest("[data-block-id]");
    const blockId = editor.dataset.blockId;
    const field = input.dataset.field;
    const value = input.value;

    // Parse nested fields like "items[0].title"
    let content = {};
    if (field.includes("[")) {
      const match = field.match(/^(\w+)\[(\d+)\]\.(\w+)$/);
      if (match) {
        const [, arr, idx, key] = match;
        content[arr] = this.#getBlockContent(blockId, arr) || [];
        content[arr][idx] = { ...(content[arr][idx] || {}), [key]: value };
      }
    } else {
      content[field] = value;
    }

    // Update local preview immediately
    this.#updateBlockPreview(blockId, content);

    // Broadcast op
    this.channel.perform("op", { op: { kind: "block_update", block_id: blockId, content } });
  }

  // --- Block reordering ---

  moveUp(event) {
    const editor = event.target.closest("[data-block-id]");
    const blockId = editor.dataset.blockId;
    const currentIdx = [...this.blockListTarget.children].indexOf(editor);
    if (currentIdx <= 0) return;
    this.channel.perform("op", { op: { kind: "block_reorder", block_id: blockId, index: currentIdx - 1 } });
  }

  moveDown(event) {
    const editor = event.target.closest("[data-block-id]");
    const blockId = editor.dataset.blockId;
    const currentIdx = [...this.blockListTarget.children].indexOf(editor);
    if (currentIdx >= this.blockListTarget.children.length - 1) return;
    this.channel.perform("op", { op: { kind: "block_reorder", block_id: blockId, index: currentIdx + 1 } });
  }

  removeBlock(event) {
    const editor = event.target.closest("[data-block-id]");
    const blockId = editor.dataset.blockId;
    editor.remove();
    const previewEl = this.previewTarget.querySelector(`[data-block-id="${blockId}"]`);
    if (previewEl) previewEl.remove();
    this.channel.perform("op", { op: { kind: "block_remove", block_id: blockId } });
  }

  // --- Page management ---

  switchPage(event) {
    const pageId = event.currentTarget.dataset.pageId;
    this.currentPageId = pageId;
    // Update tab UI
    this.element.querySelectorAll(".valoric-page-tab").forEach((tab) => {
      tab.classList.toggle("valoric-page-tab--active", tab.dataset.pageId === pageId);
    });
    // Fetch page blocks from server
    this.#fetchPage(pageId);
  }

  addPage(event) {
    const title = prompt("Page title:", "New Page");
    if (!title) return;
    this.channel.perform("op", { op: { kind: "page_add", title, slug: title.toLowerCase().replace(/[^a-z0-9]+/g, "-") } });
  }

  // --- Meta editing ---

  onMetaChange(event) {
    const field = event.target.dataset.collaborationMeta;
    const value = event.target.value;
    // Debounced save via the workspace update endpoint
    this.#saveMeta(field, value);
  }

  // --- Target switch ---

  onTargetChange(event) {
    const target = event.currentTarget.dataset.target;
    this.targetValue = target;
    this.#updateTargetUI(target);
    this.channel.perform("op", { op: { kind: "target", node: null, value: target } });
  }

  // --- Channel event handlers ---

  #onConnected() {
    this.#setConnection("connected", "connected");
    this.channel.perform("join", {
      user: { id: this.userId, name: this.userName },
      token: this.tokenValue
    });
  }

  #onDisconnected() {
    this.#setConnection("error", "disconnected");
  }

  #onRejected() {
    this.#setConnection("error", "rejected — unauthorized or at capacity");
  }

  #onReceived(data) {
    switch (data.type) {
      case "snapshot": this.#onSnapshot(data); break;
      case "ready": this.#onReady(data); break;
      case "join": this.#onJoin(data); break;
      case "leave": this.#onLeave(data); break;
      case "op": this.#onOp(data); break;
      case "error": this.#onError(data); break;
    }
  }

  #onSnapshot(data) {
    this.remoteSeq = data.seq || 0;
    // Rebuild blocks from snapshot
    if (data.blocks) {
      this.blockListTarget.innerHTML = "";
      data.blocks.forEach((block) => this.#renderBlockEditor(block));
      this.#renderPreview(data.blocks);
    }
  }

  #onReady(data) {
    // Server confirmed join
  }

  #onJoin(user) {
    // Another user joined
  }

  #onLeave(id) {
    // User left
  }

  #onOp(data) {
    if (!data.op) return;
    const op = data.op;

    if (op.kind === "block_add") {
      this.#handleRemoteBlockAdd(op, data.sequence);
    } else if (op.kind === "block_update") {
      this.#handleRemoteBlockUpdate(op, data.sequence);
    } else if (op.kind === "block_remove") {
      this.#handleRemoteBlockRemove(op, data.sequence);
    } else if (op.kind === "block_reorder") {
      this.#handleRemoteBlockReorder(op, data.sequence);
    } else if (op.kind === "page_add") {
      this.#fetchPages();
    } else if (op.kind === "page_remove") {
      this.#fetchPages();
    } else if (op.kind === "page_update") {
      this.#fetchPages();
    } else if (op.kind === "target") {
      this.targetValue = op.value;
      this.#updateTargetUI(op.value);
    }

    this.remoteSeq = data.sequence;
  }

  #onError(data) {
    this.#setConnection("error", data.code || "error");
    console.warn("[collaboration]", data);
  }

  // --- Remote block op handlers ---

  #handleRemoteBlockAdd(op, seq) {
    if (op.block_data) {
      this.#renderBlockEditor(op.block_data);
      this.#addPreviewBlock(op.block_data);
    } else {
      // Fetch updated workspace state
      this.#fetchBlocks();
    }
  }

  #handleRemoteBlockUpdate(op, seq) {
    this.#updateRemoteBlockFields(op.block_id, op.content);
    this.#updateBlockPreview(op.block_id, op.content);
  }

  #handleRemoteBlockRemove(op, seq) {
    const editor = this.blockListTarget.querySelector(`[data-block-id="${op.block_id}"]`);
    if (editor) editor.remove();
    const previewEl = this.previewTarget.querySelector(`[data-block-id="${op.block_id}"]`);
    if (previewEl) previewEl.remove();
  }

  #handleRemoteBlockReorder(op, seq) {
    this.#fetchBlocks();
  }

  // --- Block rendering ---

  #renderBlockEditor(block) {
    const existing = this.blockListTarget.querySelector(`[data-block-id="${block.id}"]`);
    if (existing) return; // Already rendered

    const el = document.createElement("div");
    el.className = "valoric-block-editor";
    el.dataset.blockId = block.id;
    el.dataset.blockType = block.type;

    const fieldsHtml = this.#buildFieldsHtml(block);
    el.innerHTML = `
      <div class="valoric-block-editor__header">
        <span class="valoric-block-editor__handle">⋮⋮</span>
        <span class="valoric-block-editor__type">${block.type.charAt(0).toUpperCase() + block.type.slice(1)}</span>
        <div class="valoric-block-editor__actions">
          <button data-action="click->collaboration#moveUp" title="Move up">↑</button>
          <button data-action="click->collaboration#moveDown" title="Move down">↓</button>
          <button data-action="click->collaboration#removeBlock" title="Remove">×</button>
        </div>
      </div>
      <div class="valoric-block-editor__fields">${fieldsHtml}</div>
    `;
    this.blockListTarget.appendChild(el);
  }

  #buildFieldsHtml(block) {
    const c = block.content || {};
    switch (block.type) {
      case "hero":
        return `
          <div class="valoric-field"><label class="valoric-label">Headline</label>
            <input type="text" class="valoric-input" value="${this.#esc(c.headline || '')}" data-field="headline" data-action="input->collaboration#onBlockFieldChange"></div>
          <div class="valoric-field"><label class="valoric-label">Subheadline</label>
            <input type="text" class="valoric-input" value="${this.#esc(c.subheadline || '')}" data-field="subheadline" data-action="input->collaboration#onBlockFieldChange"></div>
          <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
            <div class="valoric-field"><label class="valoric-label">CTA Text</label>
              <input type="text" class="valoric-input" value="${this.#esc(c.cta_text || '')}" data-field="cta_text" data-action="input->collaboration#onBlockFieldChange"></div>
            <div class="valoric-field"><label class="valoric-label">CTA URL</label>
              <input type="text" class="valoric-input" value="${this.#esc(c.cta_url || '')}" data-field="cta_url" data-action="input->collaboration#onBlockFieldChange"></div>
          </div>`;
      case "text":
        return `<div class="valoric-field"><label class="valoric-label">Content</label>
          <textarea class="valoric-textarea" rows="4" data-field="text" data-action="input->collaboration#onBlockFieldChange">${this.#esc(c.text || '')}</textarea></div>`;
      case "cta":
        return `<div class="valoric-field"><label class="valoric-label">Headline</label>
            <input type="text" class="valoric-input" value="${this.#esc(c.headline || '')}" data-field="headline" data-action="input->collaboration#onBlockFieldChange"></div>
          <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;">
            <div class="valoric-field"><label class="valoric-label">Button Text</label>
              <input type="text" class="valoric-input" value="${this.#esc(c.button_text || '')}" data-field="button_text" data-action="input->collaboration#onBlockFieldChange"></div>
            <div class="valoric-field"><label class="valoric-label">Button URL</label>
              <input type="text" class="valoric-input" value="${this.#esc(c.button_url || '')}" data-field="button_url" data-action="input->collaboration#onBlockFieldChange"></div>
          </div>`;
      case "image":
        return `<div class="valoric-field"><label class="valoric-label">Image URL</label>
            <input type="url" class="valoric-input" value="${this.#esc(c.url || '')}" data-field="url" data-action="input->collaboration#onBlockFieldChange" placeholder="https://example.com/image.jpg"></div>
          <div class="valoric-field"><label class="valoric-label">Alt Text</label>
            <input type="text" class="valoric-input" value="${this.#esc(c.alt || '')}" data-field="alt" data-action="input->collaboration#onBlockFieldChange" placeholder="Describe the image"></div>`;
      case "spacer":
        return `<div class="valoric-field"><label class="valoric-label">Height (px)</label>
          <input type="number" class="valoric-input" value="${c.height || 48}" min="8" max="400" data-field="height" data-action="input->collaboration#onBlockFieldChange"></div>`;
      case "features":
        const items = c.items || [{ title: "", description: "" }];
        return `<div class="valoric-field"><label class="valoric-label">Section Title</label>
            <input type="text" class="valoric-input" value="${this.#esc(c.title || '')}" data-field="title" data-action="input->collaboration#onBlockFieldChange"></div>
          ${items.map((item, i) => `
            <div class="valoric-field"><label class="valoric-label">Feature ${i + 1} Title</label>
              <input type="text" class="valoric-input" value="${this.#esc(item.title || '')}" data-field="items[${i}].title" data-action="input->collaboration#onBlockFieldChange"></div>
            <div class="valoric-field"><label class="valoric-label">Feature ${i + 1} Description</label>
              <input type="text" class="valoric-input" value="${this.#esc(item.description || '')}" data-field="items[${i}].description" data-action="input->collaboration#onBlockFieldChange"></div>
          `).join("")}`;
      default:
        return "";
    }
  }

  #renderPreview(blocks) {
    this.previewTarget.innerHTML = "";
    blocks.forEach((block) => this.#addPreviewBlock(block));
  }

  #addPreviewBlock(block) {
    const el = document.createElement("div");
    el.className = `vsn-block vsn-block--${block.type}`;
    el.dataset.blockId = block.id;
    el.innerHTML = this.#buildPreviewHtml(block);
    this.previewTarget.appendChild(el);
  }

  #buildPreviewHtml(block) {
    const c = block.content || {};
    switch (block.type) {
      case "hero":
        return `<div class="vsn-hero"><h1 class="vsn-hero__title">${this.#esc(c.headline || '')}</h1>
          <p class="vsn-hero__subtitle">${this.#esc(c.subheadline || '')}</p>
          <a href="#" class="vsn-hero__cta">${this.#esc(c.cta_text || '')}</a></div>`;
      case "text":
        return `<div class="vsn-text"><p>${this.#esc(c.text || '')}</p></div>`;
      case "features":
        const items = (c.items || []).map((item) =>
          `<div class="vsn-feature"><h3>${this.#esc(item.title || '')}</h3><p>${this.#esc(item.description || '')}</p></div>`
        ).join("");
        return `<div class="vsn-features">${c.title ? `<h2 class="vsn-features__title">${this.#esc(c.title)}</h2>` : ""}${items}</div>`;
      case "image":
        return c.url ? `<div class="vsn-image"><img src="${this.#esc(c.url)}" alt="${this.#esc(c.alt || '')}" class="vsn-image__img"></div>` : `<div class="vsn-image"><div class="vsn-image__placeholder">No image URL set</div></div>`;
      case "cta":
        return `<div class="vsn-cta"><h2>${this.#esc(c.headline || '')}</h2><a href="#" class="vsn-cta__btn">${this.#esc(c.button_text || '')}</a></div>`;
      case "spacer":
        return `<div class="vsn-spacer" style="height:${c.height || 48}px;"></div>`;
      default:
        return "";
    }
  }

  // --- Update helpers ---

  #updateBlockPreview(blockId, content) {
    const previewEl = this.previewTarget.querySelector(`[data-block-id="${blockId}"]`);
    if (!previewEl) return;
    // Re-render the whole block for simplicity
    const blockData = { id: blockId, type: previewEl.dataset.blockType || previewEl.className.match(/vsn-block--(\w+)/)?.[1], content: { ...this.#getBlockFullContent(blockId), ...content } };
    previewEl.innerHTML = this.#buildPreviewHtml(blockData);
  }

  #updateRemoteBlockFields(blockId, content) {
    const editor = this.blockListTarget.querySelector(`[data-block-id="${blockId}"]`);
    if (!editor) return;
    Object.entries(content).forEach(([key, value]) => {
      const input = editor.querySelector(`[data-field="${key}"]`);
      if (input && document.activeElement !== input) {
        input.value = value;
      }
    });
  }

  #getBlockContent(blockId, field) {
    const editor = this.blockListTarget.querySelector(`[data-block-id="${blockId}"]`);
    if (!editor) return null;
    const input = editor.querySelector(`[data-field="${field}"]`);
    return input ? input.value : null;
  }

  #getBlockFullContent(blockId) {
    const editor = this.blockListTarget.querySelector(`[data-block-id="${blockId}"]`);
    if (!editor) return {};
    const content = {};
    editor.querySelectorAll("[data-field]").forEach((input) => {
      content[input.dataset.field] = input.value;
    });
    return content;
  }

  // --- UI helpers ---

  #updateTargetUI(target) {
    this.element.querySelectorAll("[data-target]").forEach((btn) => {
      btn.classList.toggle("valoric-target--active", btn.dataset.target === target);
    });
  }

  #setConnection(state, label) {
    if (!this.hasConnectionTarget) return;
    this.connectionTarget.classList.remove("valoric-conn--connected", "valoric-conn--error");
    if (state === "connected") this.connectionTarget.classList.add("valoric-conn--connected");
    if (state === "error") this.connectionTarget.classList.add("valoric-conn--error");
    if (this.hasConnectionLabelTarget) {
      this.connectionLabelTarget.textContent = label;
    }
  }

  #fetchBlocks() {
    fetch(`/workspaces/${this.workspaceValue}.json`)
      .then((r) => r.json())
      .then((data) => {
        if (data.blocks) {
          this.blockListTarget.innerHTML = "";
          data.blocks.forEach((b) => this.#renderBlockEditor(b));
          this.#renderPreview(data.blocks);
        }
      })
      .catch(() => {});
  }

  #fetchPage(pageId) {
    fetch(`/workspaces/${this.workspaceValue}.json`)
      .then((r) => r.json())
      .then((data) => {
        const page = (data.pages || []).find((p) => p.id === pageId);
        if (page && page.blocks) {
          this.blockListTarget.innerHTML = "";
          page.blocks.forEach((b) => this.#renderBlockEditor(b));
          this.#renderPreview(page.blocks);
          if (this.hasBlockCountTarget) {
            this.blockCountTarget.textContent = `${page.blocks.length} blocks`;
          }
        }
      })
      .catch(() => {});
  }

  #fetchPages() {
    fetch(`/workspaces/${this.workspaceValue}.json`)
      .then((r) => r.json())
      .then((data) => {
        this.#renderPageTabs(data.pages || []);
      })
      .catch(() => {});
  }

  #renderPageTabs(pages) {
    const container = this.element.querySelector("[data-collaboration-target='pageTabs']");
    if (!container) return;
    container.innerHTML = "";
    pages.forEach((page) => {
      const tab = document.createElement("button");
      tab.className = "valoric-page-tab" + (page.id === this.homePageIdValue ? " valoric-page-tab--active" : "");
      tab.dataset.pageId = page.id;
      tab.textContent = page.title;
      tab.setAttribute("data-action", "click->collaboration#switchPage");
      container.appendChild(tab);
    });
    const addBtn = document.createElement("button");
    addBtn.className = "valoric-page-tab valoric-page-tab--add";
    addBtn.textContent = "+";
    addBtn.setAttribute("data-action", "click->collaboration#addPage");
    container.appendChild(addBtn);
  }

  #saveMetaTimer = null;
  #pendingMeta = {};

  #saveMeta(field, value) {
    this.#pendingMeta[field] = value;
    clearTimeout(this.#saveMetaTimer);
    this.#saveMetaTimer = setTimeout(() => {
      const meta = { ...this.#pendingMeta };
      this.#pendingMeta = {};
      // Send as a workspace update via channel or fetch
      fetch(`/workspaces/${this.workspaceValue}`, {
        method: "PATCH",
        headers: {
          "Content-Type": "application/json",
          "X-CSRF-Token": document.querySelector("[name='csrf-token']")?.content || "",
          "Accept": "application/json"
        },
        body: JSON.stringify({ workspace: meta })
      }).catch(() => {});
    }, 500);
  }

  #genUserId() {
    return (crypto.randomUUID ? crypto.randomUUID() : `${Date.now()}-${Math.random().toString(16).slice(2)}`);
  }

  #esc(str) {
    const div = document.createElement("div");
    div.textContent = String(str);
    return div.innerHTML.replace(/"/g, "&quot;");
  }
}
