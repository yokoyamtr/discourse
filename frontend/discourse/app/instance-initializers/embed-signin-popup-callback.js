const SESSION_KEY_PENDING = "discourse:embed:popup-callback";
const POPUP_MESSAGE_TYPE = "discourse-embed-signin-success";

export default {
  after: "inject-objects",

  initialize(owner) {
    if (!hasOpener()) {
      return;
    }

    if (paramPresent()) {
      try {
        sessionStorage.setItem(SESSION_KEY_PENDING, "1");
      } catch {}
    }

    let pending = false;
    try {
      pending = sessionStorage.getItem(SESSION_KEY_PENDING) === "1";
    } catch {}

    if (!pending) {
      return;
    }

    const currentUser = owner.lookup("service:current-user");
    if (!currentUser) {
      return;
    }

    try {
      sessionStorage.removeItem(SESSION_KEY_PENDING);
    } catch {}

    try {
      window.opener.postMessage(
        { type: POPUP_MESSAGE_TYPE },
        window.location.origin
      );
    } catch {}

    window.close();
  },
};

function hasOpener() {
  try {
    return !!window.opener && window.opener !== window;
  } catch {
    return false;
  }
}

function paramPresent() {
  try {
    const params = new URLSearchParams(window.location.search);
    return params.get("embed_signin_callback") === "1";
  } catch {
    return false;
  }
}
