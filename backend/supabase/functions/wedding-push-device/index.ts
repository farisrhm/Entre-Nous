import { adminClient, membersFor, userFromAuthHeader } from "../_shared/db.ts";
import { preferencePatch } from "../_shared/notification_preferences.ts";
import { json, preflight } from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  const early = preflight(req);
  if (early) return early;
  try {
    const admin = adminClient();
    const user = await userFromAuthHeader(
      req.headers.get("Authorization"),
      admin,
    );
    await membersFor(user.id, admin);
    const body = await req.json();
    const action = body.action;
    if (action === "preferences") {
      const patch = preferencePatch(body);
      if (Object.keys(patch).length) {
        const { error } = await admin.from("wedding_notification_preferences")
          .upsert({ ...patch, user_id: user.id });
        if (error) throw error;
      }
      const { data, error } = await admin.from(
        "wedding_notification_preferences",
      ).select(
        "enabled,thought,memory,dua,letter,voucher,sign,quiz,cinema,moment,word_game,quiz_reminder,cinema_reminder,quiz_reminder_time,cinema_reminder_time",
      ).eq(
        "user_id",
        user.id,
      )
        .maybeSingle();
      if (error) throw error;
      const {
        quiz_reminder_time = "20:00",
        cinema_reminder_time = "20:30",
        ...booleans
      } = data ?? {};
      return json({
        reminder_times: { quiz_reminder_time, cinema_reminder_time },
        preferences: data ? booleans : {
          enabled: false,
          thought: true,
          memory: true,
          dua: true,
          letter: true,
          voucher: true,
          sign: true,
          quiz: true,
          cinema: true,
          moment: true,
          word_game: true,
          quiz_reminder: false,
          cinema_reminder: false,
        },
      });
    }
    const token = body.token;
    if (typeof token !== "string" || token.length < 20 || token.length > 4096) {
      throw Error("Appareil invalide.");
    }
    if (action === "register") {
      // Upsert also moves this installation when a different member signs in.
      const { data: existing, error: readError } = await admin.from(
        "wedding_push_devices",
      ).select("user_id,enabled_at").eq("token", token).maybeSingle();
      if (readError) throw readError;
      const { error } = await admin.from("wedding_push_devices").upsert({
        token,
        user_id: user.id,
        enabled_at: existing?.user_id === user.id
          ? existing.enabled_at
          : new Date().toISOString(),
        updated_at: new Date().toISOString(),
      });
      if (error) throw error;
    } else if (action === "unregister") {
      const { error } = await admin.from("wedding_push_devices").delete().eq(
        "token",
        token,
      ).eq("user_id", user.id);
      if (error) throw error;
    } else throw Error("Action invalide.");
    return json({ ok: true });
  } catch (_) {
    return json({
      error:
        "Impossible de configurer les notifications. Vérifie ta connexion et réessaie.",
    }, 403);
  }
});
