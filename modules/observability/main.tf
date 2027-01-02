locals {
  prometheus_repo = "https://prometheus-community.github.io/helm-charts"
  grafana_repo    = "https://grafana.github.io/helm-charts"

  prometheus_url = "http://kube-prometheus-stack-prometheus.${var.namespace}.svc.cluster.local:9090"
  loki_url       = "http://loki.${var.namespace}.svc.cluster.local:3100"
  tempo_url      = "http://tempo.${var.namespace}.svc.cluster.local:3200"
  grafana_host   = "grafana.${var.domain}"

  alloy_config = <<-EOT
    discovery.kubernetes "pods" {
      role = "pod"
    }

    discovery.relabel "pods" {
      targets = discovery.kubernetes.pods.targets

      rule {
        source_labels = ["__meta_kubernetes_namespace"]
        target_label  = "namespace"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_name"]
        target_label  = "pod"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_container_name"]
        target_label  = "container"
      }
      rule {
        source_labels = ["__meta_kubernetes_pod_label_app"]
        target_label  = "app"
      }
    }

    loki.source.kubernetes "pods" {
      targets    = discovery.relabel.pods.output
      forward_to = [loki.write.local_loki.receiver]
    }

    loki.write "local_loki" {
      endpoint {
        url = "${local.loki_url}/loki/api/v1/push"
      }
    }
  EOT
}

resource "kubernetes_namespace_v1" "observability" {
  metadata {
    name = var.namespace
    labels = var.enable_sidecar_injection ? {
      "istio-injection" = "enabled"
    } : {}
  }
}

resource "helm_release" "kube_prometheus_stack" {
  name             = "kube-prometheus-stack"
  repository       = local.prometheus_repo
  chart            = "kube-prometheus-stack"
  version          = var.kube_prometheus_stack_version
  namespace        = kubernetes_namespace_v1.observability.metadata[0].name
  wait             = true
  timeout          = 300
  disable_webhooks = true

  values = [
    yamlencode({
      prometheusOperator = {
        tls = {
          enabled = false
        }
        admissionWebhooks = {
          enabled = false
        }
      }
      prometheus = {
        prometheusSpec = {
          retention                               = var.prometheus_retention
          retentionSize                           = var.prometheus_retention_size
          enableRemoteWriteReceiver               = true
          serviceMonitorSelectorNilUsesHelmValues = false
          podMonitorSelectorNilUsesHelmValues     = false
          resources = {
            requests = {
              cpu    = "150m"
              memory = "384Mi"
            }
          }
        }
      }
      alertmanager = {
        alertmanagerSpec = {
          resources = {
            requests = {
              cpu    = "50m"
              memory = "64Mi"
            }
          }
        }
      }
      grafana = merge(
        var.grafana_admin_password != null ? { adminPassword = var.grafana_admin_password } : {},
        {
          "grafana.ini" = {
            server = {
              root_url = "http://${local.grafana_host}:${var.http_port}"
            }
            security = {
              allow_embedding = true
            }
          }
          sidecar = {
            dashboards = {
              enabled         = true
              searchNamespace = "ALL"
            }
            datasources = {
              enabled                  = true
              defaultDatasourceEnabled = true
            }
          }
          additionalDataSources = [
            {
              name      = "Loki"
              type      = "loki"
              uid       = "loki"
              access    = "proxy"
              url       = local.loki_url
              isDefault = false
              jsonData = {
                derivedFields = [
                  {
                    datasourceUid = "tempo"
                    matcherRegex  = "\"trace_id\":\"(\\w+)\""
                    name          = "TraceID"
                    url           = "$${__value.raw}"
                  }
                ]
              }
            },
            {
              name      = "Tempo"
              type      = "tempo"
              uid       = "tempo"
              access    = "proxy"
              url       = local.tempo_url
              isDefault = false
              jsonData = {
                httpMethod = "GET"
                tracesToLogsV2 = {
                  datasourceUid      = "loki"
                  spanStartTimeShift = "-5m"
                  spanEndTimeShift   = "5m"
                  filterByTraceID    = true
                  filterBySpanID     = false
                }
                serviceMap = {
                  datasourceUid = "prometheus"
                }
                nodeGraph = {
                  enabled = true
                }
                lokiSearch = {
                  datasourceUid = "loki"
                }
              }
            }
          ]
      })
    })
  ]
}

resource "helm_release" "loki" {
  name       = "loki"
  repository = local.grafana_repo
  chart      = "loki"
  version    = var.loki_version
  namespace  = kubernetes_namespace_v1.observability.metadata[0].name
  wait       = true
  timeout    = 600

  values = [
    yamlencode({
      deploymentMode = "SingleBinary"
      loki = {
        image = {
          tag = var.loki_image_tag
        }
        auth_enabled = false
        commonConfig = {
          replication_factor = 1
        }
        storage = {
          type = "filesystem"
        }
        compactor = {
          working_directory      = "/var/loki/compactor"
          compaction_interval    = "10m"
          retention_enabled      = true
          retention_delete_delay = "2h"
          delete_request_store   = "filesystem"
        }
        limits_config = {
          retention_period = var.loki_retention
        }
        schemaConfig = {
          configs = [
            {
              from         = "2024-04-01"
              store        = "tsdb"
              object_store = "filesystem"
              schema       = "v13"
              index = {
                prefix = "loki_index_"
                period = "24h"
              }
            }
          ]
        }
      }
      sidecar = {
        image = {
          tag = var.loki_sidecar_image_tag
        }
      }
      singleBinary = {
        replicas = 1
        resources = {
          requests = {
            cpu    = "100m"
            memory = "256Mi"
          }
        }
      }
      backend        = { replicas = 0 }
      read           = { replicas = 0 }
      write          = { replicas = 0 }
      ingester       = { replicas = 0 }
      querier        = { replicas = 0 }
      queryFrontend  = { replicas = 0 }
      queryScheduler = { replicas = 0 }
      distributor    = { replicas = 0 }
      compactor      = { replicas = 0 }
      indexGateway   = { replicas = 0 }
      bloomCompactor = { replicas = 0 }
      bloomGateway   = { replicas = 0 }
      gateway        = { enabled = false }
      chunksCache    = { enabled = false }
      resultsCache   = { enabled = false }
      lokiCanary     = { enabled = false }
      test           = { enabled = false }
    })
  ]
}

resource "helm_release" "alloy" {
  name       = "alloy"
  repository = local.grafana_repo
  chart      = "alloy"
  version    = var.alloy_version
  namespace  = kubernetes_namespace_v1.observability.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      image = {
        distroless = var.alloy_distroless
      }
      controller = {
        type = "daemonset"
      }
      rbac = {
        create = true
      }
      alloy = {
        configMap = {
          create  = true
          content = local.alloy_config
        }
        resources = {
          requests = {
            cpu    = "50m"
            memory = "96Mi"
          }
        }
      }
    })
  ]

  depends_on = [helm_release.loki]
}

resource "helm_release" "tempo" {
  name       = "tempo"
  repository = local.grafana_repo
  chart      = "tempo"
  version    = var.tempo_version
  namespace  = kubernetes_namespace_v1.observability.metadata[0].name
  wait       = true
  timeout    = 300

  values = [
    yamlencode({
      # Tempo 2.10+ removed the opencensus receiver, which tempo-1.24.4 chart's
      # default values.yaml still emits as `opencensus: null`. Omit it cleanly.
      config = <<-EOF
        memberlist:
          cluster_label: "{{ .Release.Name }}.{{ .Release.Namespace }}"
        multitenancy_enabled: {{ .Values.tempo.multitenancyEnabled }}
        usage_report:
          reporting_enabled: {{ .Values.tempo.reportingEnabled }}
        compactor:
          compaction:
            block_retention: {{ .Values.tempo.retention }}
        distributor:
          receivers:
            {{- toYaml (omit .Values.tempo.receivers "opencensus") | nindent 8 }}
        ingester:
          {{- toYaml .Values.tempo.ingester | nindent 6 }}
        server:
          {{- toYaml .Values.tempo.server | nindent 6 }}
        storage:
          {{- toYaml .Values.tempo.storage | nindent 6 }}
        querier:
          {{- toYaml .Values.tempo.querier | nindent 6 }}
        query_frontend:
          {{- toYaml .Values.tempo.queryFrontend | nindent 6 }}
        overrides:
          {{- toYaml .Values.tempo.overrides | nindent 6 }}
          {{- if .Values.tempo.metricsGenerator.enabled }}
        metrics_generator:
          {{- if .Values.tempo.metricsGenerator.processor }}
          processor:
            {{- toYaml .Values.tempo.metricsGenerator.processor | nindent 8 }}
          {{- end }}
          {{- if .Values.tempo.metricsGenerator.registry }}
          registry:
            {{- toYaml .Values.tempo.metricsGenerator.registry | nindent 8 }}
          {{- end }}
          storage:
            path: {{ .Values.tempo.metricsGenerator.storage.path | quote }}
            {{- if .Values.tempo.metricsGenerator.storage.remote_write }}
            remote_write:
              {{- toYaml .Values.tempo.metricsGenerator.storage.remote_write | nindent 10 }}
            {{- else }}
            remote_write:
              - url: {{ .Values.tempo.metricsGenerator.remoteWriteUrl }}
            {{- end }}
          traces_storage:
            path: {{ .Values.tempo.metricsGenerator.traces_storage.path | quote }}
          {{- end }}
      EOF
      tempo = {
        tag = var.tempo_image_tag
        receivers = {
          otlp = {
            protocols = {
              grpc = {
                endpoint = "0.0.0.0:4317"
              }
              http = {
                endpoint = "0.0.0.0:4318"
              }
            }
          }
        }
        metricsGenerator = {
          enabled        = true
          remoteWriteUrl = "${local.prometheus_url}/api/v1/write"
        }
        overrides = {
          defaults = {
            metrics_generator = {
              processors = ["service-graphs", "span-metrics"]
            }
          }
        }
        resources = {
          requests = {
            cpu    = "100m"
            memory = "192Mi"
          }
        }
      }
    })
  ]

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "helm_release" "observability_extras" {
  name      = "observability-extras"
  chart     = "${path.module}/charts/observability-extras"
  namespace = kubernetes_namespace_v1.observability.metadata[0].name
  wait      = true
  timeout   = 300

  values = [
    yamlencode({
      istioNamespace       = var.istio_namespace
      spireServerNamespace = var.spire_server_namespace
      spireSystemNamespace = var.spire_system_namespace
      gatewayName          = var.gateway_name
      grafanaHost          = local.grafana_host
      grafanaService       = "kube-prometheus-stack-grafana"
      chartHash            = sha1(join("", [for f in fileset("${path.module}/charts/observability-extras", "**") : filesha1("${path.module}/charts/observability-extras/${f}")]))
    })
  ]

  depends_on = [helm_release.kube_prometheus_stack]
}
