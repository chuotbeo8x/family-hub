/**
 * Telegram Bot Quick Ingestion Adapter
 * Parses Vietnamese conversational shorthands for instant expense logging
 * Examples:
 *   "mua sua cho con 250k quy chung" -> 250,000 VND, family fund
 *   "cafe sang 35k" -> 35,000 VND, personal expense
 *   "tien dien 1tr5 quy gia dinh" -> 1,500,000 VND, family fund
 */

export interface ParsedQuickExpense {
  amount: number;
  description: string;
  isFamily: boolean;
}

export function parseTelegramQuickLog(messageText: string): ParsedQuickExpense | null {
  if (!messageText || messageText.trim().length === 0) {
    return null;
  }

  const text = messageText.trim().toLowerCase();

  // Check if expense is intended for family / common fund
  const familyKeywords = [
    'quy chung',
    'quỹ chung',
    'quy gia dinh',
    'quỹ gia đình',
    'gia dinh',
    'gia đình',
    'nha',
    'nhà',
  ];
  const isFamily = familyKeywords.some((kw) => text.includes(kw));

  // Match formats like:
  // - "1tr5", "1tr500", "2tr", "2trieu"
  // - "1.5tr", "1,5tr"
  // - "250k", "50k"
  // - raw numbers: "200000", "50000d"
  const millionPattern = /(\d+)(?:tr(\d+)|[.,](\d+)\s*(?:tr|trieu)|\s*(?:tr|trieu))\b/i;
  const thousandPattern = /(\d+)\s*k\b/i;
  const rawNumberPattern = /(\d{4,})\s*(?:d|vnd|dong)?\b/i;

  let amount = 0;
  let matchedSnippet = '';

  const millionMatch = text.match(millionPattern);
  if (millionMatch) {
    const whole = parseInt(millionMatch[1], 10);
    const fractionStr = millionMatch[2] || millionMatch[3] || '0';
    let fractionValue = 0;
    if (fractionStr.length === 1) {
      fractionValue = parseInt(fractionStr, 10) * 100000;
    } else if (fractionStr.length === 2) {
      fractionValue = parseInt(fractionStr, 10) * 10000;
    } else {
      fractionValue = parseInt(fractionStr, 10) * 1000;
    }
    amount = whole * 1000000 + fractionValue;
    matchedSnippet = millionMatch[0];
  } else {
    const thousandMatch = text.match(thousandPattern);
    if (thousandMatch) {
      amount = parseInt(thousandMatch[1], 10) * 1000;
      matchedSnippet = thousandMatch[0];
    } else {
      const rawMatch = text.match(rawNumberPattern);
      if (rawMatch) {
        amount = parseInt(rawMatch[1], 10);
        matchedSnippet = rawMatch[0];
      }
    }
  }

  if (amount <= 0 || !matchedSnippet) {
    return null;
  }

  // Extract clean description by removing amount and family keywords
  let description = text.replace(matchedSnippet, '');
  for (const kw of familyKeywords) {
    description = description.replace(kw, '');
  }
  description = description.replace(/\s+/g, ' ').trim();

  return {
    amount,
    description: description.length > 0 ? description : 'Chi tiêu nhanh',
    isFamily,
  };
}
