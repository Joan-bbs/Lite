import { useTranslation } from "react-i18next";
import { Button, Code, Flex, Text, TextField } from "@/components/admin/ui";
import {
  updateSettingsWithToast,
  useSettings,
} from "@/lib/api";
import {
  SettingCardButton,
  SettingCardCollapse,
  SettingCardLabel,
  SettingCardSelect,
  SettingCardShortTextInput,
  SettingCardSwitch,
} from "@/components/admin/SettingCard";
import React from "react";
import { toast } from "sonner";
import SettingsPageSkeleton from "@/components/admin/SettingsPageSkeleton";
import AdminPageTitle from "@/components/admin/AdminPageTitle";
import {
  ADMIN_LIST_PAGE_SIZE,
  ADMIN_LIST_PAGE_SIZE_MAX,
  ADMIN_LIST_PAGE_SIZE_MIN,
  isValidAdminPageSize,
} from "@/utils/adminPagination";

export default function GeneralSettings() {
  const { t } = useTranslation();
  const { settings, loading, error, refetch, setSettings } = useSettings();
  const [geoip_testResult, setGeoipTestResult] = React.useState<string | null>(
    null
  );
  const [geoipTestIp, setGeoipTestIp] = React.useState("");

  React.useEffect(() => {
    if (loading || window.location.hash !== "#remote-management") return;
    document.getElementById("remote-management")?.scrollIntoView({
      block: "start",
    });
  }, [loading]);

  if (loading) {
    return <SettingsPageSkeleton />;
  }

  if (error) {
    return <Text color="red">{error}</Text>;
  }

  return (
    <>
      <AdminPageTitle
        description={t(
          "settings.general.page_description",
          "配置 GeoIP 与其他全局行为。",
        )}
      >
        {t("settings.general.title")}
      </AdminPageTitle>
      <SettingCardLabel>
        {t("settings.general.admin_default_page_size")}
      </SettingCardLabel>
      <SettingCardShortTextInput
        description={t("settings.general.admin_default_page_size_description")}
        defaultValue={settings.admin_default_page_size || ADMIN_LIST_PAGE_SIZE}
        type="number"
        min={ADMIN_LIST_PAGE_SIZE_MIN}
        max={ADMIN_LIST_PAGE_SIZE_MAX}
        step={1}
        OnSave={async (data) => {
          const pageSize = Number(data);
          if (!isValidAdminPageSize(pageSize)) {
            toast.error(
              t("settings.general.admin_default_page_size_invalid", {
                min: ADMIN_LIST_PAGE_SIZE_MIN,
                max: ADMIN_LIST_PAGE_SIZE_MAX,
              }),
            );
            throw new Error("Invalid admin default page size");
          }
          await updateSettingsWithToast(
            { admin_default_page_size: pageSize },
            t,
          );
          await refetch();
        }}
      />
      <SettingCardLabel>
        <span id="remote-management">{t("navigation.remote_management")}</span>
      </SettingCardLabel>
      <SettingCardSwitch
        title={t("settings.general.allow_remote_management")}
        description={t("settings.general.allow_remote_management_description")}
        defaultChecked={Boolean(settings.allow_remote_management)}
        onChange={async (checked) => {
          await updateSettingsWithToast(
            { allow_remote_management: checked },
            t,
          );
          setSettings((current) => ({
            ...current,
            allow_remote_management: checked,
          }));
        }}
      />
      <SettingCardShortTextInput
        title={t("settings.general.remote_idle_timeout", "终端空闲保留时间（分钟）")}
        description={t(
          "settings.general.remote_idle_timeout_description",
          "远程终端无操作后的自动断开时长，可设置 5 至 240 分钟，默认 30 分钟。",
        )}
        type="number"
        min={5}
        max={240}
        step={1}
        defaultValue={String(settings.remote_idle_timeout_minutes ?? 30)}
        OnSave={async (data) => {
          const minutes = Number(String(data ?? "").trim());
          if (!Number.isInteger(minutes) || minutes < 5 || minutes > 240) {
            toast.error(
              t("settings.general.remote_idle_timeout_invalid", "请输入 5 至 240 之间的整数分钟数"),
            );
            throw new Error("Invalid remote idle timeout");
          }
          await updateSettingsWithToast(
            { remote_idle_timeout_minutes: minutes },
            t,
          );
          setSettings((current) => ({
            ...current,
            remote_idle_timeout_minutes: minutes,
          }));
        }}
      />
      <SettingCardSwitch
        title={t("settings.general.allow_mcp")}
        description={t("settings.general.allow_mcp_description")}
        defaultChecked={Boolean(settings.allow_mcp)}
        onChange={async (checked) => {
          await updateSettingsWithToast({ allow_mcp: checked }, t);
          setSettings((current) => ({
            ...current,
            allow_mcp: checked,
          }));
        }}
      />
      <SettingCardLabel>
        {t("settings.general.github_proxy", "GitHub 代理")}
      </SettingCardLabel>
      <SettingCardShortTextInput
        description={t(
          "settings.general.github_proxy_description",
          "用于主题的更新、导入和市场下载；节点部署指令勾选 GitHub 代理时会自动填入此地址，仍可再改。留空表示不使用代理。",
        )}
        defaultValue={settings.github_proxy || ""}
        placeholder={t(
          "settings.general.github_proxy_placeholder",
          "https://proxy.example.com",
        )}
        OnSave={async (data) => {
          await updateSettingsWithToast(
            { github_proxy: String(data ?? "").trim() },
            t,
          );
          await refetch();
        }}
      />
      <SettingCardLabel>{t("settings.geoip.title")}</SettingCardLabel>
      <SettingCardSwitch
        title={t("settings.geoip.enable_title")}
        description={t("settings.geoip.enable_description")}
        defaultChecked={settings.geo_ip_enabled}
        onChange={async (checked) => {
          await updateSettingsWithToast({ geo_ip_enabled: checked }, t);
        }}
      />
      <SettingCardSwitch
        title={t("settings.general.auto_order_new_clients")}
        description={t("settings.general.auto_order_new_clients_description")}
        defaultChecked={Boolean(settings.auto_order_new_clients_by_region)}
        onChange={async (checked) => {
          await updateSettingsWithToast(
            { auto_order_new_clients_by_region: checked },
            t,
          );
        }}
      />
      <SettingCardSwitch
        title={t("settings.general.remote_asn", "允许在线查询回程 ASN")}
        description={t("settings.general.remote_asn_help", "仅在本地规则未命中时，将公网路由 IP 交给第三方查询。默认关闭。")}
        defaultChecked={settings.external_asn_enabled === true}
        onChange={async (checked) => {
          await updateSettingsWithToast({ external_asn_enabled: checked }, t);
          setSettings(prev => ({ ...prev, external_asn_enabled: checked }));
        }}
      />
      <SettingCardSwitch
        title={t("settings.general.online_fx", "自动更新参考汇率")}
        description={t("settings.general.online_fx_help", "每 6 小时向 Frankfurter 请求美元参考汇率。关闭后保留已有汇率。")}
        defaultChecked={settings.auto_fx_enabled === true}
        onChange={async (checked) => {
          await updateSettingsWithToast({ auto_fx_enabled: checked }, t);
          setSettings(prev => ({ ...prev, auto_fx_enabled: checked }));
        }}
      />
      <SettingCardSelect
        title={t("settings.geoip.provider_title")}
        description={t("settings.geoip.provider_description")}
        defaultValue={settings.geo_ip_provider}
        options={[
          { value: "empty", label: t("common.none") },
          { value: "mmdb", label: "MMDB（本地数据库）" },
          { value: "ip-api", label: "ip-api.com" },
          { value: "geojs", label: "geojs.io" },
          { value: "ipinfo", label: "ipinfo.io" },
        ]}
        OnSave={async (value) => {
          await updateSettingsWithToast({ geo_ip_provider: value }, t);
        }}
      />
      <SettingCardButton
        title={t("settings.geoip.update_title")}
        onClick={async () => {
          const result = await fetch("/api/admin/update/mmdb", {
            method: "POST",
          });
          const data = await result.json();
          if (data.status === "success") {
            toast.success(t("settings.geoip.update_success"));
          } else {
            toast.error(
              data.message || t("settings.geoip.update_error")
            );
          }
        }}
      >
        {t("common.update")}
      </SettingCardButton>
      <SettingCardCollapse
        title={t("settings.geoip.test_title")}
        description={t("settings.geoip.test_description")}
      >
        <Flex className="w-full gap-2" direction="column">
          <TextField.Root
            placeholder="1.1.1.1 or 2606:4700:4700::1111"
            value={geoipTestIp}
            onChange={(event) => setGeoipTestIp(event.target.value)}
          />
          <div>
            <Button
              variant="solid"
              onClick={async () => {
                const ip = geoipTestIp.trim();
                const result = await fetch(`/api/admin/test/geoip?ip=${encodeURIComponent(ip)}`);
                const data = await result.json();
                setGeoipTestResult(
                  JSON.stringify(data.data, null, 2) || t("common.no_results")
                );
              }}
            >
              {t("settings.geoip.test_button")}
            </Button>
          </div>{" "}
          <Flex className="w-full">
            {geoip_testResult && (
              <Code
                className="w-full whitespace-pre-wrap text-sm p-3 rounded-md overflow-auto max-h-96"
                style={{ display: "block" }}
              >
                {geoip_testResult}
              </Code>
            )}
          </Flex>
        </Flex>
      </SettingCardCollapse>
    </>
  );
}
