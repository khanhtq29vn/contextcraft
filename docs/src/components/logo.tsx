import type { ComponentProps } from "react";
import styles from "./logo.module.css";

export function Logo({ className, ...props }: ComponentProps<"svg">) {
  return (
    <svg
      viewBox="0 0 688 160"
      width="688"
      height="160"
      className={[styles.root, className].filter(Boolean).join(" ")}
      data-logo=""
      aria-hidden="true"
      {...props}
    >
      <g>
        <path
          d="M40 32H30a9 9 0 0 0-9 9v78a9 9 0 0 0 9 9h10m80-96h10a9 9 0 0 1 9 9v78a9 9 0 0 1-9 9h-10"
          fill="none"
          stroke="var(--c-cpn-text)"
          strokeWidth="8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        <rect x="49" y="45" width="62" height="13" rx="6.5" fill="var(--c-cpn-blue)" />
        <rect x="54" y="64" width="52" height="13" rx="6.5" fill="var(--c-cpn-pink)" />
        <rect x="59" y="83" width="42" height="13" rx="6.5" fill="var(--c-cpn-green)" />
        <rect x="64" y="102" width="32" height="13" rx="6.5" fill="var(--c-cpn-peach)" />
      </g>
      <g
        transform="translate(174 48) scale(1.48)"
        fill="none"
        stroke="var(--c-cpn-text)"
        strokeWidth="4.8"
        strokeLinecap="round"
        strokeLinejoin="round"
      >
        <path d="M28 6C19-3 2 3 2 20s17 23 26 14" />
        <path
          d="M62 25c0 7.2-5.2 13-12 13s-12-5.8-12-13 5.2-13 12-13 12 5.8 12 13Z"
          stroke="var(--c-cpn-pink)"
        />
        <path d="M73 38V12m0 10c0-5.6 4.8-10 10.5-10S94 16.4 94 22v16" />
        <path d="M108 5v24c0 6 3.2 9 9.5 9M102 13h15.5" />
        <path d="M127 24h22c0-7-4.2-12-10.6-12-6.7 0-11.4 5.8-11.4 13 0 7.5 5.3 13 12.4 13 3.6 0 6.5-1.1 8.8-3.4" />
        <path d="m159 12 20 26m0-26-20 26" />
        <path d="M193 5v24c0 6 3.2 9 9.5 9M187 13h15.5" />
        <path d="M240 6c-9-9-26-3-26 14s17 23 26 14" />
        <path d="M251 38V12m0 11c1.7-7.3 6.1-11.5 12.3-11" />
        <path d="M294 12v26m0-13c0 7.2-5 13-11.5 13S271 32.2 271 25s5-13 11.5-13S294 17.8 294 25Z" />
        <path d="M308 38V12c0-7.8 3.9-11 10.2-10M302 13h15" />
        <path d="M331 5v24c0 6 3.2 9 9.5 9M325 13h15.5" />
      </g>
    </svg>
  );
}
