<?php

require_once "message.php";

function hello(string $name): string {
    return message($name);
}
