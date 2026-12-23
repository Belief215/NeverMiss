package com.nevermiss.config;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.annotation.Configuration;
import org.springframework.messaging.simp.config.MessageBrokerRegistry;
import org.springframework.web.socket.config.annotation.EnableWebSocketMessageBroker;
import org.springframework.web.socket.config.annotation.StompEndpointRegistry;
import org.springframework.web.socket.config.annotation.WebSocketMessageBrokerConfigurer;

@Configuration
@EnableWebSocketMessageBroker
public class WebSocketConfig implements WebSocketMessageBrokerConfigurer {

    private final SecurityBaselineProperties securityBaselineProperties;

    @Autowired
    public WebSocketConfig(SecurityBaselineProperties securityBaselineProperties) {
        this.securityBaselineProperties = securityBaselineProperties;
    }

    public WebSocketConfig() {
        this(new SecurityBaselineProperties());
    }

    /**
     * 配置消息代理（Message Broker）
     * @param config MessageBrokerRegistry对象，用于注册消息代理
     *               STOMP ≈ WebSocket + 消息封装 + 路由机制
     */
    @Override
    public void configureMessageBroker(MessageBrokerRegistry config) {
        // 客户端订阅消息的前缀（即 /topic/**）
        config.enableSimpleBroker("/topic");
        /** 客户端发送消息的前缀（即 /app/**）
         * 前端发往 /app/chat → Spring 匹配到 @MessageMapping("/chat")
         * Spring 调用该方法进行处理（相当于 HTTP 的 Controller）
         * 充当 HTTP 的 Controller，上面的topic 前缀也是同理
         */
        config.setApplicationDestinationPrefixes("/app");
    }

    @Override
    public void registerStompEndpoints(StompEndpointRegistry registry) {
        String[] allowedOrigins = securityBaselineProperties.resolvedCorsAllowedOrigins().toArray(String[]::new);
        registry.addEndpoint("/ws")
                .setAllowedOrigins(allowedOrigins);
    }
}
