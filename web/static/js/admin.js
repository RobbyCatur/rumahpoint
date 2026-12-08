(() => {
  const sidebar = document.getElementById("admin-sidebar");
  const backdrop = document.getElementById("sidebar-backdrop");
  const toggles = Array.from(document.querySelectorAll("[data-sidebar-toggle]"));
  const closes = Array.from(document.querySelectorAll("[data-sidebar-close]"));

  function setSidebarOpen(open) {
    if (!sidebar) return;
    sidebar.classList.toggle("is-open", open);
    if (backdrop) backdrop.classList.toggle("is-open", open);
    toggles.forEach((btn) => btn.setAttribute("aria-expanded", open ? "true" : "false"));
  }

  toggles.forEach((btn) => {
    btn.addEventListener("click", () => {
      const open = sidebar ? !sidebar.classList.contains("is-open") : false;
      setSidebarOpen(open);
    });
  });

  closes.forEach((btn) => {
    btn.addEventListener("click", () => setSidebarOpen(false));
  });

  if (backdrop) {
    backdrop.addEventListener("click", () => setSidebarOpen(false));
  }

  /* ---------------- Password Visibility Toggle ---------------- */

  document.addEventListener("click", (event) => {
    const btn = event.target.closest("[data-toggle-password]");
    if (!btn) return;
    const selector = btn.getAttribute("data-toggle-password");
    const target = selector
      ? document.querySelector(selector)
      : btn.closest(".input-password")?.querySelector("input");
    if (!target) return;

    const show = target.type === "password";
    target.type = show ? "text" : "password";
    btn.setAttribute("aria-pressed", show ? "true" : "false");
    btn.setAttribute(
      "aria-label",
      show ? "Sembunyikan kata sandi" : "Tampilkan kata sandi"
    );
  });

  /* ---------------- Generic Modal Manager ---------------- */

  function openModal(id) {
    const modal = document.getElementById(id);
    if (!modal) return;
    modal.classList.add("is-open");
    modal.setAttribute("aria-hidden", "false");
    const focusable = modal.querySelector(
      "input:not([type='hidden']), select, textarea, button"
    );
    if (focusable) focusable.focus();
  }

  function closeModal(modalOrId) {
    const modal =
      typeof modalOrId === "string"
        ? document.getElementById(modalOrId)
        : modalOrId;
    if (!modal) return;
    modal.classList.remove("is-open");
    modal.setAttribute("aria-hidden", "true");
  }

  document.addEventListener("click", (event) => {
    const opener = event.target.closest("[data-modal-open]");
    if (opener) {
      openModal(opener.getAttribute("data-modal-open"));
      return;
    }

    const closer = event.target.closest("[data-modal-close]");
    if (closer) {
      closeModal(closer.closest(".modal-backdrop"));
      return;
    }

    if (event.target.classList.contains("modal-backdrop")) {
      closeModal(event.target);
    }
  });

  document.addEventListener("keydown", (event) => {
    if (event.key !== "Escape") return;
    const openModals = Array.from(document.querySelectorAll(".modal-backdrop.is-open"));
    if (openModals.length) {
      closeModal(openModals[openModals.length - 1]);
      return;
    }
    if (sidebar && sidebar.classList.contains("is-open")) {
      setSidebarOpen(false);
    }
  });

  /* ---------------- Copy-to-Clipboard ---------------- */

  async function writeClipboard(text) {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return;
    }
    const helper = document.createElement("textarea");
    helper.value = text;
    helper.setAttribute("readonly", "");
    helper.style.position = "fixed";
    helper.style.opacity = "0";
    document.body.appendChild(helper);
    helper.select();
    document.execCommand("copy");
    document.body.removeChild(helper);
  }

  document.addEventListener("click", async (event) => {
    const btn = event.target.closest("[data-copy-target], [data-copy-text]");
    if (!btn) return;
    let text = btn.getAttribute("data-copy-text") || "";
    const targetSel = btn.getAttribute("data-copy-target");
    if (!text && targetSel) {
      const target = document.querySelector(targetSel);
      if (target) {
        text = "value" in target && target.value ? target.value : target.textContent || "";
      }
    }
    text = text.trim();
    if (!text) return;

    try {
      await writeClipboard(text);
      const original = btn.dataset.originalLabel || btn.textContent;
      btn.dataset.originalLabel = original;
      btn.textContent = "Tersalin";
      window.setTimeout(() => {
        btn.textContent = original;
      }, 1800);
    } catch {
      toast("Gagal menyalin teks ke clipboard.", "danger");
    }
  });

  /* ---------------- Toast Notifications ---------------- */

  function ensureToastRoot() {
    let root = document.getElementById("admin-toast-root");
    if (!root) {
      root = document.createElement("div");
      root.id = "admin-toast-root";
      root.className = "toast-root";
      root.setAttribute("aria-live", "polite");
      document.body.appendChild(root);
    }
    return root;
  }

  function toast(message, type = "neutral", duration = 3600) {
    const root = ensureToastRoot();
    const item = document.createElement("div");
    const allowed = new Set(["success", "danger", "amber", "neutral"]);
    const variant = allowed.has(type) ? type : "neutral";
    item.className = `toast toast--${variant}`;
    item.setAttribute("role", "status");

    const text = document.createElement("span");
    text.textContent = String(message || "");

    const closeBtn = document.createElement("button");
    closeBtn.type = "button";
    closeBtn.className = "toast-close";
    closeBtn.setAttribute("aria-label", "Tutup notifikasi");
    closeBtn.textContent = "×";
    closeBtn.addEventListener("click", () => item.remove());

    item.append(text, closeBtn);
    root.appendChild(item);

    if (duration > 0) {
      window.setTimeout(() => {
        if (item.parentNode) item.remove();
      }, duration);
    }
    return item;
  }

  /* ---------------- CSRF-Aware Fetch Helper ---------------- */

  function getCsrfToken() {
    const meta = document.querySelector("meta[name='csrf-token']");
    return meta ? meta.getAttribute("content") || "" : "";
  }

  async function csrfFetch(url, options = {}) {
    const opts = { credentials: "same-origin", ...options };
    const headers = new Headers(opts.headers || {});
    if (!headers.has("Accept")) {
      headers.set("Accept", "application/json");
    }
    const method = (opts.method || "GET").toUpperCase();
    if (!["GET", "HEAD", "OPTIONS"].includes(method)) {
      const token = getCsrfToken();
      if (token && !headers.has("X-CSRF-Token")) {
        headers.set("X-CSRF-Token", token);
      }
      if (
        opts.body &&
        typeof opts.body === "object" &&
        !(opts.body instanceof FormData) &&
        !(opts.body instanceof URLSearchParams) &&
        !(opts.body instanceof Blob)
      ) {
        if (!headers.has("Content-Type")) {
          headers.set("Content-Type", "application/json");
        }
        opts.body = JSON.stringify(opts.body);
      }
    }
    opts.headers = headers;
    return window.fetch(url, opts);
  }

  /* ---------------- Budget Preset Chips ---------------- */

  function normalizeDigits(value) {
    return String(value || "").replace(/[^\d]/g, "");
  }

  function syncBudgetPresetState(input) {
    if (!input) return;
    const current = normalizeDigits(input.value);
    document.querySelectorAll("[data-budget-preset]").forEach((chip) => {
      const val = normalizeDigits(chip.getAttribute("data-budget-preset"));
      chip.classList.toggle("is-active", Boolean(current) && current === val);
    });
  }

  const budgetInput = document.getElementById("filter-budget");
  if (budgetInput) {
    syncBudgetPresetState(budgetInput);
    budgetInput.addEventListener("input", () => syncBudgetPresetState(budgetInput));
  }

  document.addEventListener("click", (event) => {
    const chip = event.target.closest("[data-budget-preset]");
    if (!chip) return;
    const targetSel = chip.getAttribute("data-budget-target") || "#filter-budget";
    const target = document.querySelector(targetSel);
    if (!target) return;
    const raw = chip.getAttribute("data-budget-preset") || "";
    const formatted = raw.replace(/\B(?=(\d{3})+(?!\d))/g, ".");
    target.value = formatted;
    syncBudgetPresetState(target);
    target.focus();
  });

  /* ---------------- Modals CRUD Data Properti ---------------- */

  const autoTambahModal = document.querySelector("[data-auto-open='true']");
  if (autoTambahModal && autoTambahModal.id) {
    openModal(autoTambahModal.id);
  }

  document.addEventListener("click", (event) => {
    const editBtn = event.target.closest("[data-edit-properti]");
    if (editBtn) {
      const form = document.getElementById("form-ubah-properti");
      if (!form) return;
      const id = editBtn.getAttribute("data-id") || "";
      const template = form.getAttribute("data-action-template") || "";
      if (template && id) {
        form.setAttribute("action", template.replace("__ID__", id));
      }

      const idLabel = document.getElementById("ubah-id-label");
      if (idLabel) idLabel.textContent = id ? `#${id}` : "";

      const lokasi = editBtn.getAttribute("data-lokasi") || "";
      const lokasiSelect = document.getElementById("ubah-lokasi");
      if (lokasiSelect) lokasiSelect.value = lokasi;

      const setVal = (elId, val) => {
        const el = document.getElementById(elId);
        if (el) el.value = val || "";
      };
      setVal("ubah-luas-m2", editBtn.getAttribute("data-luas-m2"));
      setVal("ubah-luas-bangunan", editBtn.getAttribute("data-luas-bangunan"));
      setVal("ubah-kamar", editBtn.getAttribute("data-kamar"));
      setVal("ubah-kamar-mandi", editBtn.getAttribute("data-kamar-mandi"));
      setVal("ubah-usia", editBtn.getAttribute("data-usia"));
      setVal("ubah-harga", editBtn.getAttribute("data-harga"));

      const katSelect = document.getElementById("ubah-kategori");
      if (katSelect) katSelect.value = "";
      const katSekarang = editBtn.getAttribute("data-kategori") || "belum ada";
      const katHint = document.getElementById("ubah-kategori-hint");
      if (katHint) {
        katHint.textContent = `Kategori saat ini: ${katSekarang}. Biarkan otomatis agar dihitung ulang dari median terbaru kota.`;
      }

      openModal("modal-ubah-properti");
      return;
    }

    const deleteBtn = event.target.closest("[data-delete-properti]");
    if (deleteBtn) {
      const form = document.getElementById("form-hapus-properti");
      if (!form) return;
      const id = deleteBtn.getAttribute("data-id") || "";
      const template = form.getAttribute("data-action-template") || "";
      if (template && id) {
        form.setAttribute("action", template.replace("__ID__", id));
      }

      const idEl = document.getElementById("hapus-ringkasan-id");
      const lokEl = document.getElementById("hapus-ringkasan-lokasi");
      const hargaEl = document.getElementById("hapus-ringkasan-harga");
      if (idEl) idEl.textContent = id ? `#${id}` : "—";
      if (lokEl) lokEl.textContent = deleteBtn.getAttribute("data-lokasi") || "—";
      if (hargaEl) hargaEl.textContent = deleteBtn.getAttribute("data-harga") || "—";

      openModal("modal-hapus-properti");
    }
  });

  window.AdminUI = {
    openModal,
    closeModal,
    toast,
    fetch: csrfFetch,
    csrfToken: getCsrfToken,
  };
})();
