const categories = [
  "enabled",
  "thought",
  "memory",
  "dua",
  "letter",
  "voucher",
  "sign",
  "quiz",
  "cinema",
  "moment",
  "word_game",
  "quiz_reminder",
  "cinema_reminder",
];
const clocks = ["quiz_reminder_time", "cinema_reminder_time"];
export function preferencePatch(
  body: Record<string, unknown>,
): Record<string, boolean | string> {
  const patch: Record<string, boolean | string> = {};
  for (
    const [field, allowed] of [["preferences", categories], [
      "reminder_times",
      clocks,
    ]] as const
  ) {
    const value = body[field];
    if (value === undefined) continue;
    if (!value || typeof value !== "object" || Array.isArray(value)) {
      throw Error("Réglages invalides.");
    }
    for (const [key, item] of Object.entries(value)) {
      if (!allowed.includes(key)) throw Error("Réglages invalides.");
      if (field === "preferences") {
        if (typeof item !== "boolean") throw Error("Réglages invalides.");
      } else if (
        typeof item !== "string" ||
        !/^([01][0-9]|2[0-3]):[0-5][0-9]$/.test(item)
      ) throw Error("Horaire invalide.");
      patch[key] = item as boolean | string;
    }
  }
  return patch;
}
