import { adminClient, membersFor, userFromAuthHeader } from "../_shared/db.ts";
import { json, preflight } from "../_shared/http.ts";
import { cinemaRequest, movieData } from "../_shared/cinema.ts";
const cache = new Map<
  string,
  { until: number; value: Record<string, unknown> }
>();
async function tmdb(path: string): Promise<Record<string, unknown>> {
  const token = Deno.env.get("TMDB_READ_TOKEN");
  if (!token) {
    throw Error(
      "La recherche de films sera disponible dès que TMDB sera connecté.",
    );
  }
  const old = cache.get(path);
  if (old && old.until > Date.now()) return old.value;
  const response = await fetch("https://api.themoviedb.org/3" + path, {
    headers: { Authorization: `Bearer ${token}`, Accept: "application/json" },
    signal: AbortSignal.timeout(10000),
  });
  if (!response.ok) {
    throw Error(
      response.status === 429
        ? "TMDB reçoit beaucoup de demandes. Réessaie dans un instant."
        : "Le catalogue est momentanément indisponible.",
    );
  }
  const value = await response.json();
  if (cache.size >= 100) cache.delete(cache.keys().next().value!);
  cache.set(path, { until: Date.now() + 3600000, value });
  return value;
}
Deno.serve(async (req) => {
  const early = preflight(req);
  if (early) return early;
  try {
    const admin = adminClient();
    let actor;
    try {
      actor = await userFromAuthHeader(req.headers.get("authorization"), admin);
      await membersFor(actor.id, admin);
    } catch {
      return json({ error: "Connexion à votre espace requise." }, 403);
    }
    const raw = await req.text();
    if (raw.length > 1024) return json({ error: "Requête invalide." }, 400);
    const request = cinemaRequest(JSON.parse(raw));
    if (request.action === "refresh") {
      const { data, error } = await admin.from("cinema_movies").select(
        "tmdb_id",
      ).lt("refreshed_at", new Date(Date.now() - 30 * 86400000).toISOString())
        .order("refreshed_at").limit(20);
      if (error) throw Error("Actualisation indisponible.");
      await Promise.all((data ?? []).map(async (row) => {
        const movie = movieData(
          await tmdb(
            `/${row.tmdb_id < 0 ? "tv" : "movie"}/${
              Math.abs(row.tmdb_id)
            }?language=fr-FR`,
          ),
          row.tmdb_id < 0 ? "tv" : "movie",
        );
        const { error } = await admin.from("cinema_movies").update({
          metadata: movie,
          refreshed_at: new Date().toISOString(),
        }).eq("tmdb_id", row.tmdb_id);
        if (error) throw Error("Actualisation indisponible.");
      }));
      return json({ refreshed: data?.length ?? 0 });
    }
    if (request.action === "search") {
      const data = await tmdb(
        `/search/${request.mediaType}?language=fr-FR&include_adult=false&query=${
          encodeURIComponent(request.query)
        }&page=${request.page}`,
      );
      return json({
        results: (data.results as Record<string, unknown>[] ?? []).filter((m) =>
          m.adult !== true
        ).map((m) => movieData(m, request.mediaType)),
        hasMore: request.page < Math.min(Number(data.total_pages) || 1, 20),
      });
    }
    const movie = movieData(
      await tmdb(`/${request.mediaType}/${request.id}?language=fr-FR`),
      request.mediaType,
    );
    if (movie.adult) {
      return json({ error: "Ce titre ne peut pas être ajouté." }, 400);
    }
    if (request.action === "details") return json({ movie });
    // Unique PK provides idempotent additions from both devices without replacing the first author.
    const { error } = await admin.from("cinema_movies").upsert({
      tmdb_id: movie.id,
      metadata: movie,
      added_by: actor.id,
    }, { onConflict: "tmdb_id", ignoreDuplicates: true });
    if (error) throw Error("Impossible d’ajouter ce titre. Réessaie.");
    return json({ movie });
  } catch (e) {
    return json({
      error: e instanceof SyntaxError
        ? "Requête invalide."
        : e instanceof Error
        ? e.message
        : "Catalogue indisponible.",
    }, 400);
  }
});
