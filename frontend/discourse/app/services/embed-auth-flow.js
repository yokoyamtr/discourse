import Service, { service } from "@ember/service";
import EmbedAuthFlowModal from "discourse/components/modal/embed-auth-flow";
import EmbedMode from "discourse/lib/embed-mode";
import getURL from "discourse/lib/get-url";

const SESSION_KEY_FLOW_STATE = "discourse:embed:auth-flow-state";
const SESSION_KEY_INTENT = "discourse:embed:auth-flow-intent";
const STATE_POST_STORAGE_ACCESS = "post-storage-access";
const POPUP_POLL_INTERVAL_MS = 500;
const POPUP_MESSAGE_TYPE = "discourse-embed-signin-success";

function readSessionFlag(key) {
  try {
    return sessionStorage.getItem(key);
  } catch {
    return null;
  }
}

function writeSessionFlag(key, value) {
  try {
    sessionStorage.setItem(key, value);
  } catch {}
}

function clearSessionFlag(key) {
  try {
    sessionStorage.removeItem(key);
  } catch {}
}

export default class EmbedAuthFlow extends Service {
  @service capabilities;
  @service currentUser;
  @service modal;
  @service siteSettings;

  _popup = null;
  _popupTimer = null;
  _messageHandler = null;

  init() {
    super.init(...arguments);
    this._handlePostReload();
  }

  willDestroy() {
    super.willDestroy(...arguments);
    this._teardownPopupWatch();
  }

  get isActive() {
    // The flow assumes the iframe can receive its cookies after popup
    // sign-in — true when the embed is same-site to the host page (any
    // SameSite setting) or when SameSite=None is configured for cross-site
    // embeds. Validating that at runtime would need the Public Suffix List;
    // we trust the admin to enable this only on a compatible deployment.
    return EmbedMode.enabled && this.siteSettings.embed_full_app_signin_flow;
  }

  get _needsStorageAccess() {
    // Storage Access is only useful for bypassing Safari's ITP, which
    // blocks third-party cookies even when SameSite=None would allow them.
    // Same-site embeds and other browsers don't need it.
    return this.capabilities.isSafari;
  }

  get _supportsStorageAccess() {
    return (
      typeof document.hasStorageAccess === "function" &&
      typeof document.requestStorageAccess === "function"
    );
  }

  get _siteName() {
    return this.siteSettings.title;
  }

  async requestAccess({ intent = "login" } = {}) {
    if (!this.isActive) {
      return false;
    }

    if (this._needsStorageAccess && !this._supportsStorageAccess) {
      // No way to bridge cross-origin cookies. The auto-close popup would
      // dead-end the user as anonymous, so open a plain top-level login tab
      // instead — at least they can sign in there.
      this._openLegacyLoginTab(intent);
      return true;
    }

    if (this._needsStorageAccess) {
      let hasAccess = false;
      try {
        hasAccess = await document.hasStorageAccess();
      } catch {
        hasAccess = false;
      }

      if (!hasAccess) {
        this._promptForStorageAccess(intent);
        return true;
      }
    }

    this._promptForSignin(intent);
    return true;
  }

  _promptForStorageAccess(intent) {
    this.modal.show(EmbedAuthFlowModal, {
      model: {
        kind: "storage-access",
        siteName: this._siteName,
        // Runs synchronously inside the button's click handler so user
        // activation is valid for requestStorageAccess().
        onConfirm: () => {
          document
            .requestStorageAccess()
            .then(() => {
              writeSessionFlag(
                SESSION_KEY_FLOW_STATE,
                STATE_POST_STORAGE_ACCESS
              );
              writeSessionFlag(SESSION_KEY_INTENT, intent);
              window.location.reload();
            })
            .catch(() => {
              // Storage access was denied; the iframe cannot access the
              // session even after a sign-in popup, so chaining one would
              // dead-end. The user can retry their original action to be
              // re-prompted.
            });
        },
      },
    });
  }

  _promptForSignin(intent) {
    this.modal.show(EmbedAuthFlowModal, {
      model: {
        kind: "signin",
        siteName: this._siteName,
        // Runs synchronously inside the button's click handler so the popup
        // is not blocked.
        onConfirm: () => {
          this._openSigninPopup(intent);
        },
      },
    });
  }

  _openLegacyLoginTab(intent) {
    const path = intent === "signup" ? "/signup" : "/login";
    window.open(getURL(path), "_blank");
  }

  _openSigninPopup(intent) {
    const path = intent === "signup" ? "/signup" : "/login";
    const url = new URL(getURL(path), window.location.origin);
    url.searchParams.set("embed_signin_callback", "1");

    const popup = window.open(url.toString(), "_blank");
    if (!popup) {
      return;
    }

    this._popup = popup;
    this._watchPopup();
  }

  _watchPopup() {
    this._messageHandler = (event) => {
      if (event.origin !== window.location.origin) {
        return;
      }
      if (event.data?.type === POPUP_MESSAGE_TYPE) {
        this._handleSigninSuccess();
      }
    };
    window.addEventListener("message", this._messageHandler);

    // Plain close without a success message means the user cancelled — tear
    // down silently rather than treating it as sign-in success.
    this._popupTimer = setInterval(() => {
      if (this._popup?.closed) {
        this._teardownPopupWatch();
      }
    }, POPUP_POLL_INTERVAL_MS);
  }

  _teardownPopupWatch() {
    if (this._messageHandler) {
      window.removeEventListener("message", this._messageHandler);
      this._messageHandler = null;
    }
    if (this._popupTimer) {
      clearInterval(this._popupTimer);
      this._popupTimer = null;
    }
    if (this._popup && !this._popup.closed) {
      this._popup.close();
    }
    this._popup = null;
  }

  _handleSigninSuccess() {
    this._teardownPopupWatch();
    // Storage access (when needed) was granted before the popup opened and
    // persists across iframe reload, so reloading is enough to pick up the
    // session cookie that the popup just established first-party.
    window.location.reload();
  }

  _handlePostReload() {
    if (!this.isActive) {
      return;
    }

    const state = readSessionFlag(SESSION_KEY_FLOW_STATE);
    if (state !== STATE_POST_STORAGE_ACCESS) {
      return;
    }

    const intent = readSessionFlag(SESSION_KEY_INTENT) ?? "login";
    clearSessionFlag(SESSION_KEY_FLOW_STATE);
    clearSessionFlag(SESSION_KEY_INTENT);

    if (this.currentUser) {
      return;
    }

    // Storage access was granted but no session was found — guide them to
    // sign in or sign up depending on the original intent.
    this._promptForSignin(intent);
  }
}
