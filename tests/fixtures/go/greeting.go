package greeting

import "example.com/greeting/internal/message"

func Hello(name string) string {
    return message.Hello(name)
}
