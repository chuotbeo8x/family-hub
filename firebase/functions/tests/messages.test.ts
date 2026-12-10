import { describe, expect, it } from 'vitest';
import { MESSAGES, resolveLang, t } from '../src/messages';

const placeholders = (text: string): string[] =>
  [...text.matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort();

describe('câu chữ máy chủ', () => {
  it('mọi ngôn ngữ có đủ khoá và cùng tham số với tiếng Việt', () => {
    const base = MESSAGES.vi;
    for (const [lang, messages] of Object.entries(MESSAGES)) {
      expect(Object.keys(messages).sort(), lang).toEqual(
        Object.keys(base).sort(),
      );
      for (const key of Object.keys(base) as (keyof typeof base)[]) {
        expect(placeholders(messages[key]), `${lang}.${key}`).toEqual(
          placeholders(base[key]),
        );
      }
    }
  });

  it('thay tham số và mặc định tiếng Việt', () => {
    expect(t('commonFamilyMember')).toBe('Người thân');
    expect(t('commonFamilyMember', {}, 'en')).toBe('Family member');
  });

  it('đổi mã ngôn ngữ của máy về ngôn ngữ hỗ trợ', () => {
    expect(resolveLang('en-US')).toBe('en');
    expect(resolveLang('vi_VN')).toBe('vi');
    expect(resolveLang('fr')).toBe('vi');
    expect(resolveLang(undefined)).toBe('vi');
  });
});
