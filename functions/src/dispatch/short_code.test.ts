import { describe, expect, it } from "vitest";
import { isShortCode, newShortCode } from "./short_code";

describe("newShortCode", () => {
  it("makes eight characters that isShortCode accepts", () => {
    for (let i = 0; i < 200; i++) {
      const code = newShortCode();
      expect(code).toHaveLength(8);
      expect(isShortCode(code)).toBe(true);
    }
  });

  it("never uses characters that look alike", () => {
    const many = Array.from({ length: 500 }, () => newShortCode()).join("");
    expect(many).not.toMatch(/[01OIl]/);
  });

  it("is drawn from the random source", () => {
    expect(newShortCode(() => 0)).toBe("22222222");
  });
});

describe("isShortCode", () => {
  it.each(["K7m2pQx4", "abcdefgh"])("accepts %s", (code) => expect(isShortCode(code)).toBe(true));
  it.each(["K7m2pQx", "K7m2pQx45", "K7m2pQ0x", "../../ab", "K7m2pQx4 ", ""])("rejects %j", (code) =>
    expect(isShortCode(code)).toBe(false),
  );
});
