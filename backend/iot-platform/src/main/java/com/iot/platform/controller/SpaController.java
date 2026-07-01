package com.iot.platform.controller;

import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.RequestMapping;

/**
 * SPA fallback: 非 /api/** 的路径全部返回 index.html
 */
@Controller
public class SpaController {

    @RequestMapping(value = {"/{path:[^.]*}", "/{path:^(?!api).*}/**"})
    public String forward() {
        return "forward:/index.html";
    }
}
