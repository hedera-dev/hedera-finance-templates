"use client";

import { useEffect, useRef } from "react";
import { ArrowTopRightOnSquareIcon, ChevronDownIcon, PowerIcon } from "@heroicons/react/24/outline";
import { useHashPackWallet } from "~~/hooks/hcsAudit/useHashPackWallet";
import { useOutsideClick } from "~~/hooks/scaffold-hbar";
import { hashscanAccountUrl } from "~~/services/hcsAudit/mirror";
import { notification } from "~~/utils/scaffold-hbar/notification";

/**
 * The header's one connect control, in the slot the scaffold's RainbowKit button normally takes.
 * This app has no EVM signing: a compliance officer publishes through HashPack over WalletConnect,
 * so an EVM connect button here would offer a wallet that could not be authorised as a publisher —
 * the topic's submit key is a Hedera key, which an EVM address does not give us.
 *
 * It shares the wallet with the desk: `useHashPackWallet` keeps its provider and AppKit at module
 * level and every instance subscribes to the same account, so connecting here connects there.
 */
export const HederaConnectButton = () => {
  const wallet = useHashPackWallet();
  const dropdownRef = useRef<HTMLDetailsElement>(null);
  useOutsideClick(dropdownRef, () => dropdownRef.current?.removeAttribute("open"));

  // The hook keeps its errors rather than throwing, and a navbar has no room to show one.
  useEffect(() => {
    if (wallet.initError) notification.error(wallet.initError);
  }, [wallet.initError]);

  if (!wallet.accountId) {
    return (
      <button
        id="connect-hashpack"
        type="button"
        className="btn btn-primary btn-sm"
        disabled={!wallet.configured || wallet.connecting}
        title={wallet.configured ? undefined : "Set NEXT_PUBLIC_WALLET_CONNECT_PROJECT_ID to connect HashPack."}
        onClick={() => void wallet.connect()}
      >
        {wallet.connecting ? "Connecting…" : "Connect Wallet"}
      </button>
    );
  }

  return (
    <>
      <div className="flex flex-col items-end mr-2 leading-tight">
        <span id="wallet-account-id" className="text-sm font-medium">
          {wallet.accountId}
        </span>
        <span className="text-xs text-base-content/60">Hedera testnet</span>
      </div>
      <details ref={dropdownRef} className="dropdown dropdown-end leading-3">
        <summary className="btn btn-secondary btn-sm shadow-md dropdown-toggle gap-1">
          HashPack
          <ChevronDownIcon className="h-6 w-4" />
        </summary>
        <ul className="dropdown-content menu z-2 p-2 mt-2 shadow-center shadow-accent bg-base-200 rounded-box gap-1">
          <li>
            <a
              className="h-8 btn-sm rounded-xl! flex gap-3 py-3"
              href={hashscanAccountUrl(wallet.accountId)}
              target="_blank"
              rel="noreferrer"
            >
              <ArrowTopRightOnSquareIcon className="h-6 w-4" />
              <span className="whitespace-nowrap">View on HashScan</span>
            </a>
          </li>
          <li>
            <button
              id="disconnect-hashpack"
              type="button"
              className="h-8 btn-sm rounded-xl! flex gap-3 py-3 text-error"
              onClick={() => void wallet.disconnect()}
            >
              <PowerIcon className="h-6 w-4" />
              <span className="whitespace-nowrap">Disconnect</span>
            </button>
          </li>
        </ul>
      </details>
    </>
  );
};
