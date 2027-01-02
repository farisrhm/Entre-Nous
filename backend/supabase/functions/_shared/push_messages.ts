import { thoughtMessage } from "./thoughts.ts";
export function pushMessage(
  event: string,
  name: string,
  gender: string,
  variant?: unknown,
) {
  const from = /^[aeiouyhàâéèêëîïôùûü]/i.test(name)
    ? `d’${name}`
    : `de ${name}`;
  switch (event) {
    case "moment":
      return {
        title: "C’est l’instant de nous 📸",
        body: `Une photo, maintenant, là où tu es. ${name} reçoit le même signal.`,
      };
    case "moment_ready":
      return {
        title: "Votre instant est dévoilé",
        body: `${name} a envoyé sa photo. Découvrez vos deux regards.`,
      };
    // The word and its hint never reach this file: see 018_word_game.sql.
    case "word_game":
      return {
        title: "Un mot mystère pour toi 🌼",
        body: `${name} a caché un mot. À toi de le retrouver, lettre par lettre.`,
      };
    case "word_game_done":
      return (variant as { won?: unknown } | undefined)?.won === true
        ? {
          title: "Ton mot est démasqué 🌼",
          body: `${name} a trouvé. Viens voir en combien d’essais.`,
        }
        : {
          title: "Ton mot a résisté 🌙",
          body: `${name} n’a plus de pétales. Viens voir ses essais.`,
        };
    case "quiz_turn":
      return {
        title: "À toi de jouer",
        body: `${name} a terminé son quiz. Tes cinq réponses l’attendent…`,
      };
    case "quiz_ready":
      return {
        title: "Vos réponses sont dévoilées",
        body: "Découvrez ce qui vous rapproche aujourd’hui.",
      };
    case "quiz_reminder":
      return {
        title: "Votre petite pause à deux",
        body: "Cinq questions vous attendent dans votre quiz du jour.",
      };
    case "cinema_invite":
      return {
        title: "On regarde quoi ce soir ?",
        body: `${name} t’invite à choisir votre prochaine histoire.`,
      };
    case "cinema_match":
      return {
        title: "Vous avez eu la même envie",
        body: "Votre choix commun est révélé… Découvrez lequel.",
      };
    case "cinema_reminder":
      return {
        title: "Deux places, rien que pour vous",
        body: "Un film ou une série ? Retrouvez vos envies dans votre cinéma.",
      };
    case "cinema_added": {
      const data = variant && typeof variant === "object"
        ? variant as Record<string, unknown>
        : {};
      const title = typeof data.title === "string"
        ? data.title.replace(/[\r\n]/g, " ").slice(0, 100)
        : "";
      return {
        title: "Une nouvelle envie à partager",
        body: title
          ? `${name} a ajouté « ${title} » à votre cinéma.`
          : `${name} a ajouté ${
            data.media_type === "tv" ? "une série" : "un film"
          } à votre cinéma.`,
      };
    }
    case "thought":
      return thoughtMessage(variant, name, gender);
    case "memory":
      return {
        title: "Un nouveau souvenir à deux",
        body: `${name} a ajouté un souvenir à votre histoire.`,
      };
    case "dua":
      return {
        title: "Une dou‘a pour toi 🌙",
        body: `${name} t’a dédié une dou‘a.`,
      };
    case "letter":
      return {
        title: gender === "feminine"
          ? "Une lettre de ta bien-aimée 💌"
          : gender === "masculine"
          ? "Une lettre de ton bien-aimé 💌"
          : "Une lettre pour toi 💌",
        body: `${name} a déposé quelques mots pour toi.`,
      };
    case "letter_ready":
      return {
        title: "Le moment est arrivé",
        body: `Tu peux maintenant ouvrir la lettre ${from}.`,
      };
    case "sign":
      return {
        title: "Un petit signe pour toi",
        body: `${name} t’a confié un geste. Découvre-le dans votre espace.`,
      };
    case "sign_reply":
      return {
        title: "Vos deux gestes se rejoignent",
        body: `${name} a posé son geste sur le tien.`,
      };
    case "voucher":
      return {
        title: "Les petites attentions",
        body: `${name} a laissé du nouveau dans votre carnet d’attentions.`,
      };
    default:
      throw Error("Unsupported notification");
  }
}
