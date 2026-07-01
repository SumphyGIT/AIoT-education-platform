package com.iot.platform.util;

import javax.crypto.Cipher;
import javax.crypto.spec.SecretKeySpec;
import java.util.Base64;

/**
 * AES 加解密工具 — 用于 DeepSeek API Key 的数据库加密存储
 */
public class AesUtils {

    private static final String ALGORITHM = "AES";

    /**
     * 加密
     * @param plainText 明文
     * @param secret    密钥（取前16字节）
     */
    public static String encrypt(String plainText, String secret) throws Exception {
        if (plainText == null || plainText.isEmpty()) return null;
        byte[] keyBytes = fixKeyLength(secret, 16);
        SecretKeySpec keySpec = new SecretKeySpec(keyBytes, ALGORITHM);
        Cipher cipher = Cipher.getInstance(ALGORITHM);
        cipher.init(Cipher.ENCRYPT_MODE, keySpec);
        byte[] encrypted = cipher.doFinal(plainText.getBytes("UTF-8"));
        return Base64.getEncoder().encodeToString(encrypted);
    }

    /**
     * 解密
     * @param encryptedText 密文（Base64）
     * @param secret        密钥（取前16字节）
     */
    public static String decrypt(String encryptedText, String secret) throws Exception {
        if (encryptedText == null || encryptedText.isEmpty()) return null;
        byte[] keyBytes = fixKeyLength(secret, 16);
        SecretKeySpec keySpec = new SecretKeySpec(keyBytes, ALGORITHM);
        Cipher cipher = Cipher.getInstance(ALGORITHM);
        cipher.init(Cipher.DECRYPT_MODE, keySpec);
        byte[] decrypted = cipher.doFinal(Base64.getDecoder().decode(encryptedText));
        return new String(decrypted, "UTF-8");
    }

    private static byte[] fixKeyLength(String key, int length) {
        byte[] src = key.getBytes();
        byte[] dst = new byte[length];
        System.arraycopy(src, 0, dst, 0, Math.min(src.length, length));
        return dst;
    }
}
