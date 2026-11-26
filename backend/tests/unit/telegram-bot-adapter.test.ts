import { parseTelegramQuickLog } from '../../src/adapters/telegram-bot-adapter';

describe('Telegram Quick Log Parser (Vietnamese Natural Shorthand)', () => {
  it('parses "mua sua cho con 250k quy chung" accurately', () => {
    const result = parseTelegramQuickLog('mua sua cho con 250k quy chung');
    expect(result).toEqual({
      amount: 250000,
      description: 'mua sua cho con',
      isFamily: true,
    });
  });

  it('parses "cafe sang 35k" as personal expense', () => {
    const result = parseTelegramQuickLog('cafe sang 35k');
    expect(result).toEqual({
      amount: 35000,
      description: 'cafe sang',
      isFamily: false,
    });
  });

  it('parses "tien dien 1tr5 quy gia dinh" with million shorthand', () => {
    const result = parseTelegramQuickLog('tien dien 1tr5 quy gia dinh');
    expect(result).toEqual({
      amount: 1500000,
      description: 'tien dien',
      isFamily: true,
    });
  });

  it('returns null when message does not contain valid expense figures', () => {
    expect(parseTelegramQuickLog('chao buoi sang ca nha')).toBeNull();
  });
});
