package com.iot.platform.service;

import com.iot.platform.dto.ImportResult;
import com.iot.platform.dto.ImportUserRequest;
import com.iot.platform.dto.LoginRequest;
import com.iot.platform.dto.LoginResponse;
import com.iot.platform.model.User;
import com.iot.platform.repository.UserMapper;
import com.iot.platform.security.JwtUtil;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import java.util.ArrayList;
import java.util.List;

@Service
public class UserService {

    @Autowired
    private UserMapper userMapper;

    @Autowired
    private JwtUtil jwtUtil;

    @Autowired
    private PasswordEncoder passwordEncoder;

    public LoginResponse login(LoginRequest request) {
        User user = userMapper.findByUsername(request.getUsername());
        if (user == null) {
            throw new RuntimeException("账号不存在");
        }
        if (!passwordEncoder.matches(request.getPassword(), user.getPassword())) {
            throw new RuntimeException("密码错误");
        }
        String token = jwtUtil.generateToken(user.getUsername(), user.getRole(), user.getId());
        return new LoginResponse(token, user.getUsername(), user.getRole(), user.getName());
    }

    public ImportResult importUsers(List<ImportUserRequest> requests) {
        int success = 0;
        int fail = 0;
        int skip = 0;
        List<String> errors = new ArrayList<>();

        for (ImportUserRequest req : requests) {
            try {
                User existing = userMapper.findByUsername(req.getUsername());
                if (existing != null) {
                    skip++;
                    errors.add(req.getUsername() + ": 已存在，跳过");
                    continue;
                }

                User user = new User();
                user.setUsername(req.getUsername());
                user.setPassword(passwordEncoder.encode(req.getPassword()));
                user.setName(req.getName() != null ? req.getName() : req.getUsername());
                user.setRole(req.getRole() != null ? req.getRole() : "student");
                user.setClassName(req.getClassName());
                user.setStudentNo(req.getStudentNo());

                userMapper.insert(user);
                success++;
            } catch (Exception e) {
                fail++;
                errors.add(req.getUsername() + ": " + e.getMessage());
            }
        }

        return new ImportResult(success, fail, skip, errors);
    }

    // ===== 用户管理 =====

    public List<User> listAll() {
        return userMapper.selectList(null);
    }

    public User getById(Long id) {
        User user = userMapper.selectById(id);
        if (user == null) throw new RuntimeException("用户不存在");
        return user;
    }

    public User create(User user) {
        User existing = userMapper.findByUsername(user.getUsername());
        if (existing != null) throw new RuntimeException("用户名已存在: " + user.getUsername());
        if (user.getRole() == null) user.setRole("student");
        user.setPassword(passwordEncoder.encode(user.getPassword()));
        userMapper.insert(user);
        return user;
    }

    public User update(Long id, User update) {
        User user = userMapper.selectById(id);
        if (user == null) throw new RuntimeException("用户不存在");

        if (update.getName() != null) user.setName(update.getName());
        if (update.getRole() != null) user.setRole(update.getRole());
        if (update.getClassName() != null) user.setClassName(update.getClassName());
        if (update.getStudentNo() != null) user.setStudentNo(update.getStudentNo());
        if (update.getPassword() != null && !update.getPassword().isEmpty()) {
            user.setPassword(passwordEncoder.encode(update.getPassword()));
        }

        userMapper.updateById(user);
        return user;
    }

    public void delete(Long id) {
        User user = userMapper.selectById(id);
        if (user == null) throw new RuntimeException("用户不存在");
        // 不允许删除自己或最后一个admin
        userMapper.deleteById(id);
    }
}
