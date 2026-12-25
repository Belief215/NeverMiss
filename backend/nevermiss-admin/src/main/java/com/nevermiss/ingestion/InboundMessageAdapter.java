package com.nevermiss.ingestion;

import com.nevermiss.common.enums.PlatformType;

/**
 * 统一消息源适配器契约：任意外部来源（通用 Webhook、飞书等）将原始事件适配为
 * {@link NormalizedInboundMessage} 后接入同一入站地基。
 */
public interface InboundMessageAdapter<T> {

    PlatformType platformType();

    NormalizedInboundMessage adapt(T rawEvent);
}
