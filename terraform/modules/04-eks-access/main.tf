# ---- Admins (cluster-admin) ----
resource "aws_eks_access_entry" "admin" {
  for_each = toset(var.admin_access_entries)

  cluster_name  = var.cluster_name
  principal_arn = each.value
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin_cluster" {
  for_each = toset(var.admin_access_entries)

  cluster_name  = var.cluster_name
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  principal_arn = each.value

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_access_entry.admin]
}

resource "aws_iam_policy" "developer_eks" {
  count = var.developer_role_arn != "" ? 1 : 0
  name  = "${var.cluster_name}-AmazonEKSDeveloperPolicy"
  tags  = var.tags

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster", "eks:ListClusters"]
        Resource = var.cluster_arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "developer_eks" {
  count      = var.developer_role_arn != "" ? 1 : 0
  role       = element(split("/", var.developer_role_arn), length(split("/", var.developer_role_arn)) - 1)
  policy_arn = aws_iam_policy.developer_eks[0].arn
}

resource "aws_eks_access_entry" "developer" {
  count             = var.developer_role_arn != "" ? 1 : 0
  cluster_name      = var.cluster_name
  principal_arn     = var.developer_role_arn
  kubernetes_groups = [var.developer_kubernetes_group]

  lifecycle {
    precondition {
      condition     = var.developer_role_arn == "" || var.developer_kubernetes_group != ""
      error_message = "developer_kubernetes_group is required when developer_role_arn is set."
    }
  }
}
