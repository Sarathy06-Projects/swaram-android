import type { WritingStyle } from "./capabilities";

interface ScriptTable {
  start: number;
  end: number;
  code: "hi" | "ta" | "te" | "kn" | "ml";
  virama: number;
  anusvara?: number;
  visarga?: number;
  chandrabindu?: number;
  nukta?: number;
  independentVowels: Record<number, string>;
  matras: Record<number, string>;
  consonants: Record<number, string>;
  extras: Record<number, string>;
}

const DEVANAGARI: ScriptTable = {
  start: 0x0900,
  end: 0x097f,
  code: "hi",
  virama: 0x094d,
  anusvara: 0x0902,
  visarga: 0x0903,
  chandrabindu: 0x0901,
  nukta: 0x093c,
  independentVowels: {
    0x0904: "a", 0x0905: "a", 0x0906: "aa", 0x0907: "i", 0x0908: "ee",
    0x0909: "u", 0x090a: "oo", 0x090b: "ri", 0x090d: "e", 0x090e: "e",
    0x090f: "e", 0x0910: "ai", 0x0911: "o", 0x0912: "o", 0x0913: "o",
    0x0914: "au", 0x0972: "a",
  },
  matras: {
    0x093e: "aa", 0x093f: "i", 0x0940: "ee", 0x0941: "u", 0x0942: "oo",
    0x0943: "ri", 0x0945: "e", 0x0946: "e", 0x0947: "e", 0x0948: "ai",
    0x0949: "o", 0x094a: "o", 0x094b: "o", 0x094c: "au", 0x094e: "e",
  },
  consonants: {
    0x0915: "k", 0x0916: "kh", 0x0917: "g", 0x0918: "gh", 0x0919: "ng",
    0x091a: "ch", 0x091b: "chh", 0x091c: "j", 0x091d: "jh", 0x091e: "nj",
    0x091f: "t", 0x0920: "th", 0x0921: "d", 0x0922: "dh", 0x0923: "n",
    0x0924: "t", 0x0925: "th", 0x0926: "d", 0x0927: "dh", 0x0928: "n",
    0x0929: "n", 0x092a: "p", 0x092b: "ph", 0x092c: "b", 0x092d: "bh",
    0x092e: "m", 0x092f: "y", 0x0930: "r", 0x0931: "r", 0x0932: "l",
    0x0933: "l", 0x0934: "zh", 0x0935: "v", 0x0936: "sh", 0x0937: "sh",
    0x0938: "s", 0x0939: "h",
    0x0958: "q", 0x0959: "kh", 0x095a: "gh", 0x095b: "z", 0x095c: "r",
    0x095d: "rh", 0x095e: "f", 0x095f: "y",
  },
  extras: {
    0x0964: ".", 0x0965: ".", 0x0966: "0", 0x0967: "1", 0x0968: "2",
    0x0969: "3", 0x096a: "4", 0x096b: "5", 0x096c: "6", 0x096d: "7",
    0x096e: "8", 0x096f: "9",
  },
};

const TAMIL: ScriptTable = {
  start: 0x0b80,
  end: 0x0bff,
  code: "ta",
  virama: 0x0bcd,
  anusvara: 0x0b82,
  visarga: 0x0b83,
  independentVowels: {
    0x0b85: "a", 0x0b86: "aa", 0x0b87: "i", 0x0b88: "ee", 0x0b89: "u",
    0x0b8a: "oo", 0x0b8e: "e", 0x0b8f: "ae", 0x0b90: "ai", 0x0b92: "o",
    0x0b93: "oo", 0x0b94: "au",
  },
  matras: {
    0x0bbe: "aa", 0x0bbf: "i", 0x0bc0: "ee", 0x0bc1: "u", 0x0bc2: "oo",
    0x0bc6: "e", 0x0bc7: "ae", 0x0bc8: "ai", 0x0bca: "o", 0x0bcb: "oo",
    0x0bcc: "au",
  },
  consonants: {
    0x0b95: "k", 0x0b99: "ng", 0x0b9a: "s", 0x0b9c: "j", 0x0b9e: "nj",
    0x0b9f: "t", 0x0ba3: "n", 0x0ba4: "th", 0x0ba8: "n", 0x0ba9: "n",
    0x0baa: "p", 0x0bae: "m", 0x0baf: "y", 0x0bb0: "r", 0x0bb1: "r",
    0x0bb2: "l", 0x0bb3: "l", 0x0bb4: "zh", 0x0bb5: "v", 0x0bb6: "sh",
    0x0bb7: "sh", 0x0bb8: "s", 0x0bb9: "h",
  },
  extras: {
    0x0be6: "0", 0x0be7: "1", 0x0be8: "2", 0x0be9: "3", 0x0bea: "4",
    0x0beb: "5", 0x0bec: "6", 0x0bed: "7", 0x0bee: "8", 0x0bef: "9",
  },
};

const TELUGU: ScriptTable = {
  start: 0x0c00,
  end: 0x0c7f,
  code: "te",
  virama: 0x0c4d,
  anusvara: 0x0c02,
  visarga: 0x0c03,
  chandrabindu: 0x0c01,
  independentVowels: {
    0x0c05: "a", 0x0c06: "aa", 0x0c07: "i", 0x0c08: "ee", 0x0c09: "u",
    0x0c0a: "oo", 0x0c0b: "ru", 0x0c0e: "e", 0x0c0f: "e", 0x0c10: "ai",
    0x0c12: "o", 0x0c13: "o", 0x0c14: "au",
  },
  matras: {
    0x0c3e: "aa", 0x0c3f: "i", 0x0c40: "ee", 0x0c41: "u", 0x0c42: "oo",
    0x0c43: "ru", 0x0c46: "e", 0x0c47: "e", 0x0c48: "ai", 0x0c4a: "o",
    0x0c4b: "o", 0x0c4c: "au",
  },
  consonants: {
    0x0c15: "k", 0x0c16: "kh", 0x0c17: "g", 0x0c18: "gh", 0x0c19: "ng",
    0x0c1a: "ch", 0x0c1b: "chh", 0x0c1c: "j", 0x0c1d: "jh", 0x0c1e: "nj",
    0x0c1f: "t", 0x0c20: "th", 0x0c21: "d", 0x0c22: "dh", 0x0c23: "n",
    0x0c24: "t", 0x0c25: "th", 0x0c26: "d", 0x0c27: "dh", 0x0c28: "n",
    0x0c2a: "p", 0x0c2b: "ph", 0x0c2c: "b", 0x0c2d: "bh", 0x0c2e: "m",
    0x0c2f: "y", 0x0c30: "r", 0x0c31: "r", 0x0c32: "l", 0x0c33: "l",
    0x0c34: "zh", 0x0c35: "v", 0x0c36: "sh", 0x0c37: "sh", 0x0c38: "s",
    0x0c39: "h",
  },
  extras: {
    0x0c66: "0", 0x0c67: "1", 0x0c68: "2", 0x0c69: "3", 0x0c6a: "4",
    0x0c6b: "5", 0x0c6c: "6", 0x0c6d: "7", 0x0c6e: "8", 0x0c6f: "9",
  },
};

const KANNADA: ScriptTable = {
  start: 0x0c80,
  end: 0x0cff,
  code: "kn",
  virama: 0x0ccd,
  anusvara: 0x0c82,
  visarga: 0x0c83,
  independentVowels: {
    0x0c85: "a", 0x0c86: "aa", 0x0c87: "i", 0x0c88: "ee", 0x0c89: "u",
    0x0c8a: "oo", 0x0c8b: "ru", 0x0c8e: "e", 0x0c8f: "e", 0x0c90: "ai",
    0x0c92: "o", 0x0c93: "o", 0x0c94: "au",
  },
  matras: {
    0x0cbe: "aa", 0x0cbf: "i", 0x0cc0: "ee", 0x0cc1: "u", 0x0cc2: "oo",
    0x0cc3: "ru", 0x0cc6: "e", 0x0cc7: "e", 0x0cc8: "ai", 0x0cca: "o",
    0x0ccb: "o", 0x0ccc: "au",
  },
  consonants: {
    0x0c95: "k", 0x0c96: "kh", 0x0c97: "g", 0x0c98: "gh", 0x0c99: "ng",
    0x0c9a: "ch", 0x0c9b: "chh", 0x0c9c: "j", 0x0c9d: "jh", 0x0c9e: "nj",
    0x0c9f: "t", 0x0ca0: "th", 0x0ca1: "d", 0x0ca2: "dh", 0x0ca3: "n",
    0x0ca4: "t", 0x0ca5: "th", 0x0ca6: "d", 0x0ca7: "dh", 0x0ca8: "n",
    0x0caa: "p", 0x0cab: "ph", 0x0cac: "b", 0x0cad: "bh", 0x0cae: "m",
    0x0caf: "y", 0x0cb0: "r", 0x0cb1: "r", 0x0cb2: "l", 0x0cb3: "l",
    0x0cb4: "zh", 0x0cb5: "v", 0x0cb6: "sh", 0x0cb7: "sh", 0x0cb8: "s",
    0x0cb9: "h",
  },
  extras: {
    0x0ce6: "0", 0x0ce7: "1", 0x0ce8: "2", 0x0ce9: "3", 0x0cea: "4",
    0x0ceb: "5", 0x0cec: "6", 0x0ced: "7", 0x0cee: "8", 0x0cef: "9",
  },
};

const MALAYALAM: ScriptTable = {
  start: 0x0d00,
  end: 0x0d7f,
  code: "ml",
  virama: 0x0d4d,
  anusvara: 0x0d02,
  visarga: 0x0d03,
  independentVowels: {
    0x0d05: "a", 0x0d06: "aa", 0x0d07: "i", 0x0d08: "ee", 0x0d09: "u",
    0x0d0a: "oo", 0x0d0b: "ru", 0x0d0e: "e", 0x0d0f: "e", 0x0d10: "ai",
    0x0d12: "o", 0x0d13: "o", 0x0d14: "au",
  },
  matras: {
    0x0d3e: "aa", 0x0d3f: "i", 0x0d40: "ee", 0x0d41: "u", 0x0d42: "oo",
    0x0d43: "ru", 0x0d46: "e", 0x0d47: "e", 0x0d48: "ai", 0x0d4a: "o",
    0x0d4b: "o", 0x0d4c: "au", 0x0d57: "au",
  },
  consonants: {
    0x0d15: "k", 0x0d16: "kh", 0x0d17: "g", 0x0d18: "gh", 0x0d19: "ng",
    0x0d1a: "ch", 0x0d1b: "chh", 0x0d1c: "j", 0x0d1d: "jh", 0x0d1e: "nj",
    0x0d1f: "t", 0x0d20: "th", 0x0d21: "d", 0x0d22: "dh", 0x0d23: "n",
    0x0d24: "t", 0x0d25: "th", 0x0d26: "d", 0x0d27: "dh", 0x0d28: "n",
    0x0d29: "n", 0x0d2a: "p", 0x0d2b: "ph", 0x0d2c: "b", 0x0d2d: "bh",
    0x0d2e: "m", 0x0d2f: "y", 0x0d30: "r", 0x0d31: "r", 0x0d32: "l",
    0x0d33: "l", 0x0d34: "zh", 0x0d35: "v", 0x0d36: "sh", 0x0d37: "sh",
    0x0d38: "s", 0x0d39: "h",
    0x0d7a: "n", 0x0d7b: "n", 0x0d7c: "r", 0x0d7d: "l", 0x0d7e: "l", 0x0d7f: "k",
  },
  extras: {
    0x0d66: "0", 0x0d67: "1", 0x0d68: "2", 0x0d69: "3", 0x0d6a: "4",
    0x0d6b: "5", 0x0d6c: "6", 0x0d6d: "7", 0x0d6e: "8", 0x0d6f: "9",
  },
};

const TABLES: readonly ScriptTable[] = [
  DEVANAGARI,
  TAMIL,
  TELUGU,
  KANNADA,
  MALAYALAM,
];

function findScriptTable(cp: number): ScriptTable | null {
  for (const t of TABLES) {
    if (cp >= t.start && cp <= t.end) return t;
  }
  return null;
}

const NUKTA_OVERRIDES: Record<number, string> = {
  0x0915: "q",
  0x0916: "kh",
  0x0917: "gh",
  0x091c: "z",
  0x0921: "r",
  0x0922: "rh",
  0x092b: "f",
  0x092f: "y",
};

const CHILLU_CONSONANTS = new Set([0x0d7a, 0x0d7b, 0x0d7c, 0x0d7d, 0x0d7e, 0x0d7f]);

function shouldTransliterateTable(
  table: ScriptTable,
  recognitionMode: "auto" | "fixed",
  targetLanguage: string | null,
  policy: WritingStyle,
  perLangPrefs?: Record<string, WritingStyle>,
): boolean {
  if (recognitionMode === "fixed") {
    const fixedStyle =
      (targetLanguage && perLangPrefs?.[targetLanguage]) ?? policy;
    if (targetLanguage && targetLanguage === table.code) {
      return fixedStyle === "romanized";
    }
    return policy === "romanized";
  }

  // Automatic recognition mode: obey configurable auto-mode output-script policy.
  if (policy === "native") {
    return false;
  }
  const perLang = perLangPrefs?.[table.code];
  return perLang === undefined || perLang === "romanized";
}

const DEVANAGARI_BILABIALS = new Set([0x092a, 0x092b, 0x092c, 0x092d, 0x092e]);

function tamilContextConsonant(
  cp: number,
  defaultCons: string,
  prevViramaBaseCp: number,
  nextAfterViramaCp: number,
): string {
  if (nextAfterViramaCp !== -1) {
    if (cp === 0x0b9a && nextAfterViramaCp === 0x0b9a) return "ch";
    if (cp === 0x0b99 && nextAfterViramaCp === 0x0b95) return "n";
    if (cp === 0x0bb1 && nextAfterViramaCp === 0x0bb1) return "t";
    return defaultCons;
  }

  if (prevViramaBaseCp === 0x0b9a && cp === 0x0b9a) return "ch";
  if (prevViramaBaseCp === 0x0b9e && cp === 0x0b9a) return "j";
  if (prevViramaBaseCp === 0x0b99 && cp === 0x0b95) return "g";
  if (prevViramaBaseCp === 0x0bb1 && cp === 0x0bb1) return "r";
  if (prevViramaBaseCp === 0x0ba9 && cp === 0x0bb1) return "dr";
  if ((prevViramaBaseCp === 0x0ba3 || prevViramaBaseCp === 0x0ba9) && cp === 0x0b9f) return "d";
  if (prevViramaBaseCp === 0x0bae && cp === 0x0baa) return "b";
  if (prevViramaBaseCp === 0x0ba8 && cp === 0x0ba4) return "dh";
  return defaultCons;
}

function transliterateSpan(chars: string[], table: ScriptTable): string {
  const out: string[] = [];
  let i = 0;
  let prevViramaBaseCp = -1;

  while (i < chars.length) {
    const cp = chars[i]!.codePointAt(0)!;
    const extra = table.extras[cp];
    if (extra !== undefined) {
      out.push(extra);
      prevViramaBaseCp = -1;
      i++;
      continue;
    }

    const vowel = table.independentVowels[cp];
    if (vowel !== undefined) {
      out.push(vowel);
      prevViramaBaseCp = -1;
      i++;
      continue;
    }

    if (cp === table.anusvara) {
      const nextCp = i + 1 < chars.length ? chars[i + 1]!.codePointAt(0)! : -1;
      if (table.code === "hi") {
        out.push(DEVANAGARI_BILABIALS.has(nextCp) ? "m" : "n");
      } else {
        out.push("m");
      }
      prevViramaBaseCp = -1;
      i++;
      continue;
    }
    if (cp === table.chandrabindu) {
      out.push("n");
      prevViramaBaseCp = -1;
      i++;
      continue;
    }
    if (cp === table.visarga) {
      const nextCp = i + 1 < chars.length ? chars[i + 1]!.codePointAt(0)! : -1;
      if (table.code === "ta" && cp === 0x0b83 && nextCp === 0x0baa) {
        out.push("f");
        const afterCons = i + 2 < chars.length ? chars[i + 2]!.codePointAt(0)! : -1;
        const matra = table.matras[afterCons];
        if (afterCons === table.virama) {
          i += 3;
        } else if (matra !== undefined) {
          out.push(matra);
          i += 3;
        } else {
          out.push("a");
          i += 2;
        }
        prevViramaBaseCp = -1;
        continue;
      }
      out.push("h");
      prevViramaBaseCp = -1;
      i++;
      continue;
    }

    let cons = table.consonants[cp];
    if (cons !== undefined) {
      if (CHILLU_CONSONANTS.has(cp)) {
        out.push(cons);
        prevViramaBaseCp = -1;
        i++;
        continue;
      }

      // Check nukta immediately after base consonant
      if (table.nukta && i + 1 < chars.length && chars[i + 1]!.codePointAt(0) === table.nukta) {
        cons = NUKTA_OVERRIDES[cp] ?? cons;
        i++;
      }

      const nextCp = i + 1 < chars.length ? chars[i + 1]!.codePointAt(0)! : -1;
      if (nextCp === table.virama) {
        const afterCons = i + 2 < chars.length ? chars[i + 2]!.codePointAt(0)! : -1;
        const effective =
          table.code === "ta"
            ? tamilContextConsonant(cp, cons, prevViramaBaseCp, afterCons)
            : cons;
        // Explicit virama: skip inherent 'a'
        out.push(effective);
        prevViramaBaseCp = cp;
        i += 2;
        continue;
      }

      const effective =
        table.code === "ta"
          ? tamilContextConsonant(cp, cons, prevViramaBaseCp, -1)
          : cons;
      prevViramaBaseCp = -1;

      const matra = table.matras[nextCp];
      if (matra !== undefined) {
        out.push(effective + matra);
        i += 2;
        continue;
      }

      // Word-final Devanagari consonant schwa drop for natural Hindi romanization
      const atEndOfWord = i + 1 >= chars.length;
      if (table.code === "hi" && atEndOfWord && out.length > 0) {
        out.push(effective);
      } else {
        out.push(`${effective}a`);
      }
      i++;
      continue;
    }

    if (cp === table.virama || cp === table.nukta || cp === 0x200c || cp === 0x200d) {
      i++;
      continue;
    }

    prevViramaBaseCp = -1;
    const matraOnly = table.matras[cp];
    if (matraOnly !== undefined) {
      out.push(matraOnly);
      i++;
      continue;
    }

    out.push(chars[i]!);
    i++;
  }

  return out.join("");
}

function capitalizeSentenceStarts(text: string): string {
  return text.replace(/(^\s*|[.!?]\s+)([a-z])/g, (_, prefix: string, ch: string) => {
    return `${prefix}${ch.toUpperCase()}`;
  });
}

/**
 * Normalizes and optionally transliterates Indic script runs to Romanized Latin
 * while keeping existing English words, numbers, and punctuation intact.
 */
export function formatOutputScript(options: {
  text: string;
  recognitionMode?: "auto" | "fixed";
  targetLanguage?: string | null;
  writingStyle?: WritingStyle;
  perLanguageWritingPreferences?: Record<string, WritingStyle>;
  autoCapitalization?: boolean;
}): string {
  const normalized = options.text
    .replace(/\s+/g, " ")
    .replace(/ +([.,!?;:])/g, "$1")
    .trim();
  if (!normalized) return "";

  const mode = options.recognitionMode ?? (options.targetLanguage ? "fixed" : "auto");
  const style = options.writingStyle ?? "native";
  if (style === "native") {
    return options.autoCapitalization === false
      ? normalized
      : capitalizeSentenceStarts(normalized);
  }

  const codepoints = Array.from(normalized);
  const out: string[] = [];
  let idx = 0;

  while (idx < codepoints.length) {
    const cp = codepoints[idx]!.codePointAt(0)!;
    const table = findScriptTable(cp);

    if (
      table &&
      shouldTransliterateTable(
        table,
        mode,
        options.targetLanguage ?? null,
        style,
        options.perLanguageWritingPreferences,
      )
    ) {
      const span: string[] = [];
      while (idx < codepoints.length) {
        const cur = codepoints[idx]!.codePointAt(0)!;
        const curTable = findScriptTable(cur);
        if (curTable?.code === table.code || cur === 0x200c || cur === 0x200d) {
          span.push(codepoints[idx]!);
          idx++;
        } else {
          break;
        }
      }
      out.push(transliterateSpan(span, table));
    } else {
      out.push(codepoints[idx]!);
      idx++;
    }
  }

  const joined = out.join("").replace(/ +([.,!?;:])/g, "$1");
  return options.autoCapitalization === false ? joined : capitalizeSentenceStarts(joined);
}
