// TUI-плагин уведомлений. Живёт внутри клетки, поэтому вместо D-Bus и звука
// отправляет одну JSON-строку в хостовый systemd-сокет. Семантика событий
// повторяет встроенный opencode.notifications (дедуп форм и разрешений,
// подавление "Session done" после ошибки и при живом субагенте), кроме трёх
// осознанных отличий: прерывание молчит, завершение субагента молчит, текст
// уведомления всегда берётся из заголовка сессии.
import { connect } from "node:net";
import { Plugin } from "@opencode/plugin/tui";

type Payload = {
  title: string;
  message: string;
  notify: boolean;
  sound: boolean;
};

type Renderer = {
  on(event: "focus" | "blur", listener: () => void): unknown;
  off(event: "focus" | "blur", listener: () => void): unknown;
};

const socketPath = `${process.env.XDG_RUNTIME_DIR ?? "/run/user/1000"}/opencode-notify.sock`;

function clean(value: string, limit: number) {
  return value
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, limit);
}

// Уведомления best-effort: отсутствие сокета или хоста не должно ломать сессию.
function send(payload: Payload) {
  try {
    const socket = connect(socketPath);
    socket.on("error", () => {});
    socket.unref?.();
    socket.end(
      JSON.stringify({
        ...payload,
        title: clean(payload.title, 200) || "OpenCode",
        message: clean(payload.message, 500),
      }) + "\n",
    );
  } catch {
    // ignore
  }
}

export default Plugin.define({
  id: "local.notify",
  setup(context) {
    const renderer = context.renderer as unknown as Renderer;
    let focused: boolean | undefined;

    const onFocus = () => {
      focused = true;
    };
    const onBlur = () => {
      focused = false;
    };
    renderer.on("focus", onFocus);
    renderer.on("blur", onBlur);

    const forms = new Set<string>();
    const permissions = new Set<string>();
    const errored = new Set<string>();
    const terminal = new Set<string>();

    const getSession = (id: string) => context.data.session.get(id);
    const titleOf = (id: string) => getSession(id)?.title || "OpenCode";
    const isSubagent = (id: string) => getSession(id)?.parentID !== undefined;
    const hasRunningChild = (id: string) =>
      context.data.session.family(id).some(
        (child) =>
          child !== id &&
          getSession(child)?.parentID === id &&
          context.data.session.status(child) === "running",
      );

    const emit = (id: string, message: string, extra?: string) => {
      const body = extra ? `${message}: ${extra}` : message;
      send({
        title: titleOf(id),
        message: body,
        // Тост только для основной сессии и только когда терминал не в фокусе
        // (или фокус ещё неизвестен). Субагенты дают только звук.
        notify: !isSubagent(id) && focused !== true,
        sound: true,
      });
    };

    const started = (id: string) => {
      errored.delete(id);
      terminal.delete(id);
    };

    const ended = (id: string) => {
      if (terminal.has(id)) return;
      terminal.add(id);
      if (errored.has(id)) {
        errored.delete(id);
        return;
      }
      emit(id, "Session done");
    };

    const disposers = [
      context.data.on("form.created", (event) => {
        if (forms.has(event.data.form.id)) return;
        forms.add(event.data.form.id);
        emit(event.data.form.sessionID, "Input needs response", event.data.form.title);
      }),
      context.data.on("form.replied", (event) => forms.delete(event.data.id)),
      context.data.on("form.cancelled", (event) => forms.delete(event.data.id)),
      context.data.on("permission.asked", (event) => {
        if (permissions.has(event.data.id)) return;
        permissions.add(event.data.id);
        emit(event.data.sessionID, "Permission needs input");
      }),
      context.data.on("permission.replied", (event) => permissions.delete(event.data.requestID)),
      context.data.on("session.execution.started", (event) => started(event.data.sessionID)),
      context.data.on("session.execution.succeeded", (event) => {
        const id = event.data.sessionID;
        if (isSubagent(id) || hasRunningChild(id)) return;
        ended(id);
      }),
      // Прерывание — действие пользователя, отдельный сигнал о нём не нужен;
      // помечаем сессию завершённой, чтобы поздний succeeded не дал "Session done".
      context.data.on("session.execution.interrupted", (event) => {
        terminal.add(event.data.sessionID);
      }),
      context.data.on("session.execution.failed", (event) => {
        const id = event.data.sessionID;
        if (terminal.has(id)) return;
        if (errored.has(id)) {
          ended(id);
          return;
        }
        errored.add(id);
        const error = event.data.error;
        if (error.type !== "provider.free-limit" && error.type !== "provider.go-limit") {
          emit(id, error.message);
        }
        ended(id);
      }),
    ];

    return () => {
      for (const dispose of disposers) dispose();
      renderer.off("focus", onFocus);
      renderer.off("blur", onBlur);
    };
  },
});
