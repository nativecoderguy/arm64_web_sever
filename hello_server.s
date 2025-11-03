//
// A simple "Hello, World!" web server for macOS on arm64 (Apple Silicon).
//
// This program performs the following steps:
// 1. Creates a TCP socket.
// 2. Binds the socket to port 8080 on all interfaces.
// 3. Listens for incoming connections.
// 4. Enters an infinite loop to accept connections.
// 5. For each connection:
//    - Reads the incoming HTTP request (and ignores it).
//    - Writes a hardcoded HTTP "Hello, World!" response.
//    - Closes the client connection.
//
// macOS arm64 syscalls are invoked using `svc #0x80`.
// The syscall number is loaded into register x16.
// For standard "UNIX-class" syscalls, the number is (2 << 24) | syscall_index.
//
// Syscall numbers (Corrected for modern macOS):
// - exit:   (2 << 24) | 1   = 0x2000001
// - read:   (2 << 24) | 3   = 0x2000003
// - write:  (2 << 24) | 4   = 0x2000004
// - close:  (2 << 24) | 6   = 0x2000006
// - accept: (2 << 24) | 30  = 0x200001E  // <-- Corrected
// - socket: (2 << 24) | 97  = 0x2000061  // <-- Corrected
// - bind:   (2 << 24) | 104 = 0x2000068  // <-- Corrected
// - listen: (2 << 24) | 106 = 0x200006A  // <-- Corrected
//

// Data Section
.data
.align 4
response_msg:
    .ascii "HTTP/1.1 200 OK\r\n"
    .ascii "Content-Type: text/plain\r\n"
    .ascii "Content-Length: 14\r\n"      // "Hello, World!\n" is 14 bytes
    .ascii "Connection: close\r\n"       // Tell client to close after response
    .ascii "\r\n"                       // End of headers
    .ascii "Hello, World!\n"            // The body
response_msg_end:
    .ascii "" // Marker for end of message

// Calculate the length of the response message at assembly time
response_len = response_msg_end - response_msg

// Text (Code) Section
.text
.global _main
.align 4

_main:
    // --- Standard function prologue ---
    stp x29, x30, [sp, #-16]! // Push frame pointer (x29) and link register (x30) to stack
    mov x29, sp               // Set new frame pointer

    // --- 1. Create socket() ---
    // int socket(int domain, int type, int protocol)
    // x0 = AF_INET (2)
    // x1 = SOCK_STREAM (1)
    // x2 = 0 (IPPROTO_TCP)
    mov x0, #2
    mov x1, #1
    mov x2, #0
    movz x16, #0x0061
    movk x16, #0x0200, lsl #16  // syscall for socket (0x02000061)
    svc #0x80                 // Call kernel

    // Check for error (syscalls return -1 on error, stored in x0)
    cmp x0, #0
    b.lt _exit_error          // Branch if less than 0

    // Save the server's socket file descriptor in a callee-saved register
    mov x19, x0               // x19 will hold server_fd

    // --- 2. Bind() ---
    // int bind(int sockfd, const struct sockaddr *addr, socklen_t addrlen)
    // We need to create a `struct sockaddr_in` on the stack.
    // struct sockaddr_in {
    //   uint8_t  sin_len;       // 1 byte
    //   uint8_t  sin_family;    // 1 byte (AF_INET = 2)
    //   uint16_t sin_port;      // 2 bytes (htons(8080) = 0x901F)
    //   struct   in_addr sin_addr; // 4 bytes (INADDR_ANY = 0)
    //   char     sin_zero[8];   // 8 bytes (padding)
    // }; // Total 16 bytes

    sub sp, sp, #16           // Allocate 16 bytes on stack for sockaddr_in
    mov x1, sp                // x1 = address of our struct on the stack

    // Zero out the struct memory
    str xzr, [sp, #0]         // Zero first 8 bytes
    str xzr, [sp, #8]         // Zero last 8 bytes

    // Fill in the struct fields
    mov w3, #16
    strb w3, [sp, #0]         // sin_len = 16
    mov w3, #2
    strb w3, [sp, #1]         // sin_family = AF_INET (2)
    mov w3, #0x901F           // sin_port = htons(8080). 8080=0x1F90, network order=0x901F
    strh w3, [sp, #2]         // Store half-word (16 bits)
    // sin_addr is already 0 (INADDR_ANY)

    // Call bind()
    mov x0, x19               // x0 = server_fd
    // x1 = &sockaddr (already set)
    mov x2, #16               // x2 = addrlen (16)
    movz x16, #0x0068
    movk x16, #0x0200, lsl #16  // syscall for bind (0x02000068)
    svc #0x80

    add sp, sp, #16           // Deallocate sockaddr_in from stack
    cmp x0, #0                // Check for error
    b.lt _exit_error

    // --- 3. Listen() ---
    // int listen(int sockfd, int backlog)
    mov x0, x19               // x0 = server_fd
    mov x1, #5                // x1 = backlog (5)
    movz x16, #0x006A
    movk x16, #0x0200, lsl #16  // syscall for listen (0x0200006A)
    svc #0x80

    cmp x0, #0                // Check for error
    b.lt _exit_error

_accept_loop:
    // --- 4. Accept() ---
    // int accept(int sockfd, struct sockaddr *addr, socklen_t *addrlen)
    // We'll pass NULL for addr and addrlen to keep it simple.
    mov x0, x19               // x0 = server_fd
    mov x1, #0                // x1 = NULL
    mov x2, #0                // x2 = NULL
    movz x16, #0x001E
    movk x16, #0x0200, lsl #16  // syscall for accept (0x0200001E)
    svc #0x80

    cmp x0, #0                // Check for error
    b.lt _exit_error          // If accept fails, exit (simple error handling)

    // Save client socket descriptor in x20
    mov x20, x0               // x20 will hold client_fd

    // --- 5. Read() the request ---
    // We need a buffer to read the request into, but we'll just ignore it.
    // ssize_t read(int fd, void *buf, size_t count)
    sub sp, sp, #1024         // Allocate 1024-byte buffer on stack
    mov x0, x20               // x0 = client_fd
    mov x1, sp                // x1 = buffer
    mov x2, #1024             // x2 = buffer size
    movz x16, #0x0003
    movk x16, #0x0200, lsl #16  // syscall for read (0x02000003)
    svc #0x80
    add sp, sp, #1024         // Deallocate buffer

    // We don't check for read errors, just proceed to write

    // --- 6. Write() the response ---
    // ssize_t write(int fd, const void *buf, size_t count)
    mov x0, x20               // x0 = client_fd
    adrp x1, response_msg@PAGE     // Load page address of response_msg
    add x1, x1, response_msg@PAGEOFF // Add page offset for full address
    mov x2, #response_len     // x2 = length of our response
    movz x16, #0x0004
    movk x16, #0x0200, lsl #16  // syscall for write (0x02000004)
    svc #0x80

    // --- 7. Close() the client socket ---
    // int close(int fd)
    mov x0, x20               // x0 = client_fd
    movz x16, #0x0006
    movk x16, #0x0200, lsl #16  // syscall for close (0x02000006)
    svc #0x80
    // We ignore close() errors

    b _accept_loop            // Loop back to accept a new connection

_exit_error:
    // Simple error exit. We should ideally close the server socket,
    // but for this example, we just exit with status 1.
    mov x0, #1                // Exit code 1 (error)
    b _exit

_exit_clean:
    // Clean exit (though our program loops forever)
    // Close the server socket
    mov x0, x19
    movz x16, #0x0006
    movk x16, #0x0200, lsl #16  // syscall for close (0x02000006)
    svc #0x80

    mov x0, #0                // Exit code 0 (success)

_exit:
    // --- Standard function epilogue ---
    // Note: _exit_error jumps here, so stack must be balanced.
    // Our stack is balanced *except* for the initial frame.
    mov sp, x29               // Restore stack pointer
    ldp x29, x30, [sp], #16   // Pop frame pointer and link register

    // --- Call exit() syscall ---
    movz x16, #0x0001
    movk x16, #0x0200, lsl #16  // syscall for exit (0x02000001)
    svc #0x80                 // Call kernel

    // Should be unreachable
    ret

