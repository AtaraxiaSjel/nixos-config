import { appendFileSync } from "node:fs";
function ring(title: string, body: string) {
  try {
    // \x07 — standart BEL (sound/urgent window); OSC 9 — notification (WezTerm/Foot/Ghostty/iTerm2)
    // For kitty - use OSC 99 (\x1b]99;i=1:d=0;...\x1b\\)
    appendFileSync("/dev/tty", `\x07\x1b]9;${title}: ${body}\x07`);
  } catch {
    process.stderr.write("\x07");
  }
}
export default {
  id: "tui-notify",
  async setup(ctx: any) {
    await ctx?.event?.subscribe?.((evt: any) => {
      const type = evt?.type ?? "";
      if (type === "session.execution.succeeded") {
        ring("OpenCode", "Task completed");
      } else if (type === "session.execution.failed" || type === "session.error") {
        ring("OpenCode", "Runtime error");
      } else if (
        type === "permission.asked" ||
        type === "permission.v2.asked" ||
        type === "question.asked" ||
        type === "question.v2.asked"
      ) {
        ring("OpenCode", "Need your attention");
      }
    });
  },
};
